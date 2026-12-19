-- SoTCharacterSync export: one entry per guild character on this account,
-- in SoTDB.chars.characters (keyed by full name "First Last") plus
-- SoTDB.chars.json for SoT Companion.
--
-- Scope (decided 2026-11-09): gear, talents, professions, stats,
-- reputations, currencies, collections, Legacy, PvP. No bags, no bank.
-- Every API and shape below was measured by probe runs 1-3
-- (web/docs/FOREVER_PLAN.md, "SoTCharacterSync"). Field names follow the
-- WotLK addon where the meaning is the same.

local _, SoT = ...
local ns = SoT.chars

local TARGET_GUILD = "Stalkers of Time"
ns.TARGET_GUILD = TARGET_GUILD
local DEBOUNCE = 5 -- seconds: many events fire together (login, gear swap)
local MAJOR_FACTION_PVP_RANK = 2800 -- "PvP Rank Points": renown level = honor rank 0-14
local MAJOR_FACTION_LEGACY = 2802 -- "Legacy Track": level 1-90
local HONOR_CURRENCY = 1792

local ITEM_QUALITY_NAMES = {
	[0] = "Poor", [1] = "Common", [2] = "Uncommon", [3] = "Rare",
	[4] = "Epic", [5] = "Legendary", [6] = "Artifact", [7] = "Heirloom",
}

ns.ITEM_QUALITY_NAMES = ITEM_QUALITY_NAMES -- Own.lua

local played -- { total, level, at } from TIME_PLAYED_MSG, once per login

-- Value or nil when secret.
local function S(v)
	if ns.IsSecret(v) then
		return nil
	end
	return v
end

-- base + pos + neg, or nil when any part is secret: inside instances the
-- client hides combat stats (measured 2026-11-09, UnitAttackPower in a
-- dungeon), and arithmetic on a secret errors.
local function SumOrNil(base, pos, neg)
	if base == nil or ns.IsSecret(base) or ns.IsSecret(pos) or ns.IsSecret(neg) then
		return nil
	end
	return base + (pos or 0) + (neg or 0)
end

local function NonEmpty(s)
	s = S(s)
	if type(s) == "string" and s ~= "" then
		return s
	end
	return nil
end

---------------------------------------------------------------------------
-- Identity. UnitName returns first and last name separately (measured).
---------------------------------------------------------------------------
local function FullName()
	local first, last = UnitName("player")
	first, last = S(first), S(last)
	if not first then
		return nil
	end
	if last and last ~= "" then
		return first .. " " .. last
	end
	return first
end

local GENDERS = { [2] = "Male", [3] = "Female" }

---------------------------------------------------------------------------
-- Gear: GetInventoryItemLink + C_Item.GetItemInfo (no global GetItemInfo
-- on Forever) + C_Item.GetDetailedItemLevelInfo (real item level).
-- GetAverageItemLevel is broken (always /16), so averageItemLevel is ours.
---------------------------------------------------------------------------
-- Armor and magic resistances from an item's own stats: RESISTANCE0_NAME is
-- armor (measured, probe 2); 1-6 are expected to be holy, fire, nature,
-- frost, shadow, arcane (untested - no resistance gear yet).
local RESISTANCE_KEYS = {
	[0] = "armor", [1] = "holy", [2] = "fire", [3] = "nature", [4] = "frost", [5] = "shadow", [6] = "arcane",
}

local function ItemResistances(link)
	local ok, stats = pcall(C_Item.GetItemStats, link)
	if not ok or type(stats) ~= "table" then
		return nil, nil
	end
	local armor, resistances = nil, nil
	for school, key in pairs(RESISTANCE_KEYS) do
		local value = S(stats["RESISTANCE" .. school .. "_NAME"])
		if type(value) == "number" and value ~= 0 then
			if school == 0 then
				armor = value
			else
				resistances = resistances or {}
				resistances[key] = value
			end
		end
	end
	return armor, resistances
end

-- The item's tooltip as the game draws it, as plain lines - by ID, so it's
-- the item itself (the same for everyone), not this character's copy with
-- its enchant and durability. The website reads its stats, armor, binding
-- and so on from these lines, and shows them as the item's tooltip (probe 4:
-- Blizzard's API has no Forever items). The sell price line is left out
-- (sellPrice has it as a number). A row drawn in two parts ("Head" left,
-- "Plate" right) is one line, "left<TAB>right", so the site shows it on one
-- row too.
local function TooltipLines(itemId)
	local ok, data = pcall(C_TooltipInfo.GetItemByID, itemId)
	if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then
		return nil
	end
	local lines = {}
	for _, line in ipairs(data.lines) do
		if not line.price then
			local left, right = S(line.leftText), S(line.rightText)
			left = type(left) == "string" and left ~= "" and left or nil
			right = type(right) == "string" and right ~= "" and right or nil
			if left and right then
				lines[#lines + 1] = left .. "\t" .. right
			elseif left or right then
				lines[#lines + 1] = left or right
			end
		end
	end
	return #lines > 0 and lines or nil
end

-- One item from its link (worn, in bags, or GetItemInfo's plain link for a
-- bank item - then without enchant and gems).
local function ItemFromLink(link, slot)
	local itemId, enchantId = link:match("item:(%d+):(%d*)")
	if not itemId then
		return nil
	end
	local name, _, quality, _, requiredLevel, itemType, itemSubType, _, equipLoc, icon, sellPrice = C_Item.GetItemInfo(link)
	local itemLevel = C_Item.GetDetailedItemLevelInfo(link)
	local gemIds = {}
	for i = 1, 4 do
		local _, gemLink = C_Item.GetItemGem(link, i)
		local gemId = gemLink and gemLink:match("item:(%d+)")
		gemIds[i] = tonumber(gemId) or 0
	end
	local armor, resistances = ItemResistances(link)
	return {
		slot = slot,
		itemId = tonumber(itemId),
		enchantId = tonumber(enchantId) or 0,
		gemIds = gemIds,
		name = S(name),
		level = S(itemLevel),
		quality = quality and ITEM_QUALITY_NAMES[quality] or nil,
		itemType = S(itemType),
		itemSubType = S(itemSubType),
		equipLocType = equipLoc and (equipLoc:gsub("^INVTYPE_", "")) or nil,
		equipLocName = equipLoc and _G[equipLoc] or nil,
		iconId = S(icon), -- Forever returns a file ID, not a path
		link = link,
		armor = armor,
		resistances = resistances,
		requiredLevel = S(requiredLevel), -- 0.9.0
		sellPrice = S(sellPrice), -- copper
		tooltip = TooltipLines(tonumber(itemId)),
	}
end

ns.ItemFromLink = function(link, slot)
	return ItemFromLink(link, slot)
end

local function CollectEquipment()
	local items, sum, count = {}, 0, 0
	for slot = 1, 19 do
		local link = S(GetInventoryItemLink("player", slot))
		local item = link and ItemFromLink(link, slot)
		if item then
			local current, maximum = GetInventoryItemDurability(slot)
			item.durability = current and { current = current, max = maximum } or nil
			items[#items + 1] = item
			-- Shirt (4) and tabard (19) don't count toward item level.
			if slot ~= 4 and slot ~= 19 and type(item.level) == "number" then
				sum, count = sum + item.level, count + 1
			end
		end
	end
	local average = count > 0 and math.floor(sum / count * 100 + 0.5) / 100 or nil
	return items, average
end

---------------------------------------------------------------------------
-- Gear sets (Equipment Manager, measured in probe 2): every saved set with
-- its items per slot. A set only changes when the player saves it in game.
-- Worn and bag items give a full link (enchant, gems); an item in the bank
-- has no readable link away from the bank, so it gets GetItemInfo's plain
-- one (name, level, armor - no enchant or gems), or just its ID.
---------------------------------------------------------------------------
local function SetItemLink(location, itemId)
	if not location or not EquipmentManager_GetLocationData then
		return nil, false
	end
	local ok, data = pcall(EquipmentManager_GetLocationData, location)
	if not ok or type(data) ~= "table" then
		return nil, false
	end
	local link
	if data.isBags and data.bag and data.slot then
		link = S(C_Container.GetContainerItemLink(data.bag, data.slot))
	elseif data.isPlayer and data.slot then
		link = S(GetInventoryItemLink("player", data.slot))
	end
	-- The location must still hold this very item.
	if link and tonumber(link:match("item:(%d+)")) ~= itemId then
		link = nil
	end
	return link, data.isBank == true
end

local function CollectGearSets()
	if not (C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs) then
		return nil
	end
	local sets = {}
	for _, setID in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
		local name, icon, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(setID)
		local ids = C_EquipmentSet.GetItemIDs(setID) or {}
		local locations = C_EquipmentSet.GetItemLocations(setID) or {}
		local items = {}
		for slot = 1, 19 do
			local itemId = S(ids[slot])
			if type(itemId) == "number" and itemId > 0 then
				local link, inBank = SetItemLink(S(locations[slot]), itemId)
				local item = link and ItemFromLink(link, slot)
				if not item then
					local _, plainLink = C_Item.GetItemInfo(itemId)
					item = S(plainLink) and ItemFromLink(plainLink, slot) or { slot = slot, itemId = itemId }
					item.enchantId, item.gemIds = nil, nil
				end
				item.inBank = inBank or nil
				items[#items + 1] = item
			end
		end
		sets[#sets + 1] = {
			id = S(setID),
			name = S(name),
			iconId = S(icon),
			isEquipped = isEquipped == true,
			items = items,
		}
	end
	return sets
end

---------------------------------------------------------------------------
-- Talents: one spec per class (measured). Trait tree via the active config;
-- selected node -> activeEntry -> definitionID -> spellID (measured).
-- Shape matches the website's Forever handling (web commit c7344250):
-- talents.first_points = { format = "trait", configId, importString, selected }.
---------------------------------------------------------------------------
local function CollectTalents()
	local specIndex = C_SpecializationInfo.GetSpecialization()
	local specId, specName, _, _, role
	if type(specIndex) == "number" then
		specId, specName, _, _, role = C_SpecializationInfo.GetSpecializationInfo(specIndex)
	end
	local talents = { first_tree = S(specName), active_group = 1, specId = S(specId), role = S(role) }
	local configId = C_ClassTalents.GetActiveConfigID()
	if not configId then
		return talents -- below ~level 11 there is no config (GuildArmory)
	end
	local selected = {}
	local info = C_Traits.GetConfigInfo(configId)
	local treeId = info and info.treeIDs and info.treeIDs[1]
	local nodes = treeId and C_Traits.GetTreeNodes(treeId) or {}
	for _, nodeId in ipairs(nodes) do
		local node = C_Traits.GetNodeInfo(configId, nodeId)
		if node and (node.ranksPurchased or 0) > 0 and node.activeEntry then
			local entry = C_Traits.GetEntryInfo(configId, node.activeEntry.entryID)
			local definition = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
			selected[#selected + 1] = {
				nodeId = nodeId,
				entryId = node.activeEntry.entryID,
				rank = node.activeEntry.rank,
				maxRanks = node.maxRanks,
				spellId = definition and definition.spellID or nil,
			}
		end
	end
	talents.first_points = {
		format = "trait",
		configId = configId,
		treeId = treeId,
		importString = NonEmpty(C_Traits.GenerateImportString(configId)),
		selected = selected,
	}
	return talents
end

---------------------------------------------------------------------------
-- Professions: GetProfessions positions 1-2 primary, 3 archaeology,
-- 4 fishing, 5 cooking (measured). Own skill levels are real (unlike the
-- guild roster). WotLK-shaped keys plus a full list.
---------------------------------------------------------------------------
local function CollectProfessions()
	local result = { list = {} }
	local indexes = { GetProfessions() }
	for position = 1, 7 do
		local index = indexes[position]
		if type(index) == "number" then
			local name, _, skill, maxSkill, _, _, skillLine = GetProfessionInfo(index)
			name = S(name)
			if name then
				result.list[#result.list + 1] = {
					position = position, name = name, skillLine = S(skillLine),
					skill = S(skill), maxSkill = S(maxSkill),
				}
				if position == 1 then
					result.first, result.firstSkill = name, S(skill)
				elseif position == 2 then
					result.second, result.secondSkill = name, S(skill)
				elseif position == 4 then
					result.fishing = S(skill)
				elseif position == 5 then
					result.cooking = S(skill)
				end
			end
		end
	end
	return result
end

---------------------------------------------------------------------------
-- Stats (measured run 1). Kept under stats.first_stats like WotLK.
---------------------------------------------------------------------------
local function CollectStats()
	local function stat(i)
		return S((UnitStat("player", i)))
	end
	local base, effectiveArmor = UnitArmor("player")
	local apBase, apPos, apNeg = UnitAttackPower("player")
	local rapBase, rapPos, rapNeg = UnitRangedAttackPower("player")
	local _, powerToken = UnitPowerType("player")
	return {
		first_stats = {
			strength = stat(1), agility = stat(2), stamina = stat(3),
			intellect = stat(4), spirit = stat(5),
			armor = S(effectiveArmor) or S(base),
			health = S(UnitHealthMax("player")),
			powerType = S(powerToken),
			power = S(UnitPowerMax("player")),
			attackPower = SumOrNil(apBase, apPos, apNeg),
			rangedAttackPower = SumOrNil(rapBase, rapPos, rapNeg),
			crit = S(GetCritChance()),
			rangedCrit = S(GetRangedCritChance()),
			spellCrit = S(GetSpellCritChance(2)),
			spellPower = S(GetSpellBonusDamage(2)),
			healing = S(GetSpellBonusHealing()),
			haste = S(GetHaste()),
			hit = S(GetHitModifier()),
			spellHit = S(GetSpellHitModifier()),
			dodge = S(GetDodgeChance()),
			parry = S(GetParryChance()),
			block = S(GetBlockChance()),
		},
	}
end

---------------------------------------------------------------------------
-- Reputation (measured): every row, headers included, after expanding all
-- headers (collapsed headers hide their children). WotLK keys name /
-- standing / value / max, plus factionId and threshold.
---------------------------------------------------------------------------
local function CollectReputation()
	-- Expand only when something is collapsed: expanding can fire
	-- UPDATE_FACTION, which would schedule another save (see ScheduleSave).
	for i = 1, C_Reputation.GetNumFactions() do
		local f = C_Reputation.GetFactionDataByIndex(i)
		if f and f.isHeader and f.isCollapsed then
			C_Reputation.ExpandAllFactionHeaders()
			break
		end
	end
	local rows = {}
	for i = 1, C_Reputation.GetNumFactions() do
		local f = C_Reputation.GetFactionDataByIndex(i)
		if f and S(f.name) then
			rows[#rows + 1] = {
				name = f.name,
				factionId = S(f.factionID),
				standing = S(f.reaction),
				value = S(f.currentStanding),
				min = S(f.currentReactionThreshold),
				max = S(f.nextReactionThreshold),
				isHeader = f.isHeader and true or false,
				isChild = f.isChild and true or false,
				atWar = f.atWarWith and true or false,
			}
		end
	end
	return rows
end

---------------------------------------------------------------------------
-- Currency (measured): list rows have no ID, so it comes from the row link.
-- Honor is its own currency (1792, measured).
---------------------------------------------------------------------------
local function CollectCurrency()
	local items = {}
	for i = 1, C_CurrencyInfo.GetCurrencyListSize() do
		local c = C_CurrencyInfo.GetCurrencyListInfo(i)
		if c and not c.isHeader and S(c.name) then
			local link = C_CurrencyInfo.GetCurrencyListLink(i)
			items[#items + 1] = {
				name = c.name,
				currencyId = link and C_CurrencyInfo.GetCurrencyIDFromLink(link) or nil,
				count = S(c.quantity),
				max = S(c.maxQuantity),
			}
		end
	end
	local honor = C_CurrencyInfo.GetCurrencyInfo(HONOR_CURRENCY)
	return { honor = honor and S(honor.quantity) or nil, items = items }
end

---------------------------------------------------------------------------
-- Collections: collected mount IDs (isCollected = return 11, doc), pet and
-- toy counts.
---------------------------------------------------------------------------
local function CollectCollections()
	local mounts = {}
	for _, id in ipairs(C_MountJournal.GetMountIDs() or {}) do
		local isCollected = select(11, C_MountJournal.GetMountInfoByID(id))
		if isCollected == true then
			mounts[#mounts + 1] = id
		end
	end
	local _, petsOwned = C_PetJournal.GetNumPets()
	return {
		mountIds = mounts,
		petsOwned = S(petsOwned),
		toys = S(C_ToyBox.GetNumLearnedDisplayedToys()),
	}
end

---------------------------------------------------------------------------
-- Legacy (measured run 2): the whole achievement list is Legacy, 1 Legacy
-- Point each. GetAchievementInfo(category, index): id, name, points,
-- completed, month, day, year (2-digit), description, flags, icon, reward.
-- The "Legacy Track" major faction (2802) level is exported next to it;
-- whether it equals the points is not confirmed yet.
---------------------------------------------------------------------------
-- Legacy is per WoW account (probe 2, 2026-12-04): the account-wide
-- achievements (flag 0x20000, 65 of the 111) give the Legacy Points, and
-- points = Legacy Track level. The other 46 (flags 0, e.g. exploration) count
-- as completed on every character too, but `earnedBy` names who did it.
local ACCOUNT_WIDE = 0x20000

local function IsAccountWide(flags)
	-- No bit library needed: is bit 17 set?
	return type(flags) == "number" and math.floor(flags / ACCOUNT_WIDE) % 2 == 1
end

local function CollectLegacy()
	local categories, achievements, completedCount, points = {}, {}, 0, 0
	for _, catId in ipairs(GetCategoryList() or {}) do
		local title, parentId = GetCategoryInfo(catId)
		categories[#categories + 1] = { id = catId, title = S(title), parentId = S(parentId) }
		for i = 1, (GetCategoryNumAchievements(catId, true)) or 0 do
			local id, name, _, completed, month, day, year, _, flags, _, reward, _, _, earnedBy = GetAchievementInfo(catId, i)
			if type(id) == "number" then
				local a = {
					id = id,
					categoryId = catId,
					name = S(name),
					completed = completed == true,
					reward = NonEmpty(reward),
					accountWide = IsAccountWide(S(flags)),
				}
				if a.completed then
					completedCount = completedCount + 1
					if a.accountWide then
						points = points + 1
					end
					a.earnedBy = NonEmpty(S(earnedBy))
					if year and month and day then
						a.completedOn = string.format("%04d-%02d-%02d", 2000 + year, month, day)
					end
				else
					a.criteria = {}
					for c = 1, GetAchievementNumCriteria(id) or 0 do
						local text, _, done, quantity, required = GetAchievementCriteriaInfo(id, c, true)
						a.criteria[c] = { text = S(text), done = done == true, quantity = S(quantity), required = S(required) }
					end
				end
				achievements[#achievements + 1] = a
			end
		end
	end
	local track = C_MajorFactions.GetMajorFactionData(MAJOR_FACTION_LEGACY)
	return {
		completed = completedCount, -- every completed achievement, not the points
		total = #achievements,
		points = points, -- completed account-wide achievements = Legacy Points (0.7.0)
		trackLevel = track and S(track.renownLevel) or nil,
		trackMax = track and S(track.maxLevel) or nil,
		categories = categories,
		achievements = achievements,
	}
end

---------------------------------------------------------------------------
-- PvP (measured run 3): honor rank is the "PvP Rank Points" major faction
-- (2800): renown level = rank 0-14, 750 points per level, weekly progressive
-- cap (weekNumber, currentWeekProgressiveMaxLevel). GetPVPLifetimeStats =
-- lifetime HK + highest rank (Enum.PvPRanks: Rank_1 = 5 .. Rank_14 = 18).
---------------------------------------------------------------------------
local function CollectPvp()
	local lifetimeHK, highestRankEnum = GetPVPLifetimeStats()
	local rank = C_MajorFactions.GetMajorFactionProgressionInfo(MAJOR_FACTION_PVP_RANK)
	highestRankEnum = S(highestRankEnum)
	return {
		lifetimeHonorableKills = S(lifetimeHK),
		highestRank = (type(highestRankEnum) == "number" and highestRankEnum >= 5) and (highestRankEnum - 4) or 0,
		rank = rank and S(rank.renownLevel) or nil,
		rankPoints = rank and S(rank.renownReputationEarned) or nil,
		rankPointsToNext = rank and S(rank.renownLevelThreshold) or nil,
		rankMax = rank and S(rank.maxLevel) or nil,
		weekNumber = rank and S(rank.weekNumber) or nil,
		weekMaxRank = rank and S(rank.currentWeekProgressiveMaxLevel) or nil,
		honor = S(UnitHonor("player")),
		honorMax = S(UnitHonorMax("player")),
		honorLevel = S(UnitHonorLevel("player")),
		pvpName = NonEmpty(UnitPVPName("player")),
	}
end

---------------------------------------------------------------------------
local lastSaveAt = 0 -- GetTime() of the last save
local unsaved -- a noisy event's save left out (ScheduleSave)

local function InTargetGuild()
	local guildName = GetGuildInfo("player")
	return S(guildName) == TARGET_GUILD
end

function ns.CollectCharacter()
	local name = FullName()
	if not name then
		return nil
	end
	local _, classFile, classId = UnitClass("player")
	local _, raceFile, raceId = UnitRace("player")
	local _, guildRank, guildRankIndex = GetGuildInfo("player")
	local lifetimeHK = GetPVPLifetimeStats()
	local equipment, averageItemLevel = CollectEquipment()
	local db = SoTDB.chars
	local levelUps = db.levelUps and db.levelUps[name] or {}
	return {
		-- WotLK-compatible
		name = name,
		class = S(classFile),
		race = S(raceFile),
		gender = GENDERS[UnitSex("player")],
		guildRank = S(guildRank),
		guildRankIndex = S(guildRankIndex),
		level = S(UnitLevel("player")),
		gold = S(GetMoney()), -- copper
		equipment = { first_equipment = equipment },
		talents = CollectTalents(),
		honorableKills = S(lifetimeHK),
		achievementPoints = 0, -- always 0 on Forever; Legacy replaces it
		stats = CollectStats(),
		professions = CollectProfessions(),
		reputation = CollectReputation(),
		currency = CollectCurrency(),
		levelUps = levelUps,
		updatedAt = time(),
		-- Forever additions
		client = "forever", -- which game this came from; the website will import wotlk too
		guid = S(UnitGUID("player")),
		classId = S(classId),
		raceId = S(raceId),
		realm = GetRealmName(),
		averageItemLevel = averageItemLevel,
		xp = { current = S(UnitXP("player")), max = S(UnitXPMax("player")), rested = S(GetXPExhaustion()) },
		played = played,
		preset = S(C_GameRules.GetForeverExperiencePreset()), -- Enum: 0 Classic, 1 Enhanced
		legacy = CollectLegacy(),
		pvp = CollectPvp(),
		collections = CollectCollections(),
		gearSets = CollectGearSets(), -- 0.8.0
	}
end

local reportedErrors = {}

-- Stats hidden right now (secret, e.g. inside an instance) keep the last
-- value read outside, instead of the export dropping them.
local function KeepHiddenStats(character, previous)
	local now = character.stats and character.stats.first_stats
	local before = previous and previous.stats and previous.stats.first_stats
	if not now or not before then
		return
	end
	for key, value in pairs(before) do
		if now[key] == nil then
			now[key] = value
		end
	end
end

-- Adds or refreshes this character's entry. Never removes one: at logout
-- the client already reports "not in guild" (measured for SoTGuildSync),
-- so a missing guild is never treated as "left the guild" here. The
-- guild roster sync tells the site who is still a member.
local function Save(trigger)
	if not InTargetGuild() then
		return false
	end
	local ok, character = pcall(ns.CollectCharacter)
	if not ok then
		-- Saves run on frequent events (skill-ups, loot): report each
		-- distinct error once per session, not on every attempt.
		local message = tostring(character)
		if not reportedErrors[message] then
			reportedErrors[message] = true
			ns.Print("export failed: " .. message)
		end
		return false
	end
	if not character or not character.level then
		return false
	end
	character.trigger = trigger
	character.quests = ns.QuestsForExport and ns.QuestsForExport(character.name) or nil
	if SoT.own then
		character.ownBis = SoT.own:Export(character.name) -- SoT 1.8.0
		character.hasBis = SoT.own:Has(character.name) -- 1.9.0
		character.offBis = SoT.bis:ExportOff(character.name) -- 1.11.0
	end
	lastSaveAt = GetTime()
	unsaved = nil
	SoTDB.chars.characters = SoTDB.chars.characters or {}
	KeepHiddenStats(character, SoTDB.chars.characters[character.name])
	SoTDB.chars.characters[character.name] = character
	-- The JSON for the Companion is built at logout / reload (below): the
	-- file reaches the disk only then, and encoding every character took
	-- ~15 ms (2 characters, measured) - a hitch on every save.
	return true, character
end
ns.SaveCharacter = Save

-- Events that come all the time while questing or farming (each kill, each
-- loot): a save at most every NOISY_EVERY seconds; one left out is taken
-- at logout.
local NOISY = { PLAYER_XP_UPDATE = true, PLAYER_MONEY = true, CURRENCY_DISPLAY_UPDATE = true }
local NOISY_EVERY = 60

local pending = false
local afterCombat -- a save asked for in combat, taken when it ends
local function ScheduleSave(trigger)
	-- Events caused by our own save (e.g. UPDATE_FACTION after expanding
	-- reputation headers) must not schedule the next one.
	if pending or GetTime() - lastSaveAt < 2 then
		return
	end
	if NOISY[trigger] and GetTime() - lastSaveAt < NOISY_EVERY then
		unsaved = unsaved or trigger
		return
	end
	-- Never in combat: a save reads gear, talents and stats in one go.
	if InCombatLockdown() then
		afterCombat = afterCombat or trigger
		return
	end
	pending = true
	C_Timer.After(DEBOUNCE, function()
		pending = false
		if InCombatLockdown() then
			afterCombat = afterCombat or trigger
			return
		end
		Save(trigger)
	end)
end

ns.On("PLAYER_REGEN_ENABLED", function()
	if afterCombat then
		local trigger = afterCombat
		afterCombat = nil
		ScheduleSave(trigger)
	end
end)

-- The file is written now: the last changes, then the Companion's JSON.
ns.On("PLAYER_LOGOUT", function()
	if unsaved or afterCombat then
		Save("PLAYER_LOGOUT")
	end
	if SoTDB.chars and SoTDB.chars.characters then
		local ok, json = pcall(ns.EncodeJSON, SoTDB.chars.characters)
		if ok then
			SoTDB.chars.json = json
		end
	end
end)
ns.ScheduleSave = ScheduleSave -- Quests.lua: after the scan and each hand-in

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.On("PLAYER_ENTERING_WORLD", function(_, isInitialLogin, isReloadingUi)
	SoTDB.chars = SoTDB.chars or {}
	if isInitialLogin or isReloadingUi then
		-- Prints "Total time played" to chat, once per login/reload.
		RequestTimePlayed()
	end
	ScheduleSave("PLAYER_ENTERING_WORLD")
end)

ns.On("TIME_PLAYED_MSG", function(_, total, thisLevel)
	played = { total = S(total), level = S(thisLevel), at = time() }
	ScheduleSave("TIME_PLAYED_MSG")
end)

-- PLAYER_LEVEL_UP payload starts with the new level (doc).
ns.On("PLAYER_LEVEL_UP", function(_, newLevel)
	local name = FullName()
	newLevel = S(newLevel)
	if name and type(newLevel) == "number" then
		SoTDB.chars.levelUps = SoTDB.chars.levelUps or {}
		SoTDB.chars.levelUps[name] = SoTDB.chars.levelUps[name] or {}
		table.insert(SoTDB.chars.levelUps[name], { level = newLevel, achievedAt = time() })
	end
	ScheduleSave("PLAYER_LEVEL_UP")
end)

for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "TRAIT_CONFIG_UPDATED", "SKILL_LINES_CHANGED",
	"PLAYER_MONEY", "UPDATE_FACTION", "CURRENCY_DISPLAY_UPDATE", "ACHIEVEMENT_EARNED",
	"NEW_MOUNT_ADDED", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "PLAYER_GUILD_UPDATE", "PLAYER_XP_UPDATE",
	"EQUIPMENT_SETS_CHANGED" }) do
	ns.On(event, function()
		ScheduleSave(event)
	end)
end

ns.commands.export = function()
	local ok, c = Save("manual")
	if ok then
		ns.Print(("saved %s: level %s, %d items, %d talents, %d Legacy points (%d/%d achievements), rank %s. /reload to write it."):format(
			c.name, tostring(c.level), #c.equipment.first_equipment,
			#(c.talents.first_points and c.talents.first_points.selected or {}),
			c.legacy.points, c.legacy.completed, c.legacy.total, tostring(c.pvp.rank)))
	else
		ns.Print("not saved (only characters in " .. TARGET_GUILD .. ")")
	end
end
