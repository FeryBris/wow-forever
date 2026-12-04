-- SoTCharacterSync probe 2: the data planned next (web docs/TODO.md, "More
-- Forever data"): Legacy per account, gear sets, raid lockouts, pets,
-- attunement quests, resistances.
--
--   /sotchar probe2, wait for "done", then /reload or log out.
--
-- Saved to SoTCharacterSyncDB.probe2["First Last"], one entry per character,
-- so running it on two characters of the same account shows whether Legacy
-- is shared. Every call goes through ns.Capture (values, types, secrets).
--
-- APIs, all checked against the Forever export:
--   doc:    C_EquipmentSet.*, C_PetInfo.*, C_StableInfo.*, C_QuestLog.*,
--           C_SpellBook.IsSpellKnown, C_Spell.GetSpellName, C_Item.GetItemStats,
--           C_MajorFactions.*, UnitCreatureFamily, UnitResistance, UnitExists
--   exists: GetSavedInstanceInfo, GetSavedInstanceEncounterInfo,
--           GetNumSavedInstances, GetNumSavedWorldBosses, GetSavedWorldBossInfo,
--           RequestRaidInfo, GetAchievementInfo, GetNumCompletedAchievements,
--           GetPetExperience, GetPetActionInfo, HasPetUI, IsPetActive,
--           IsPlayerSpell, IsSpellKnown, EquipmentManager_GetLocationData
--           (FrameXML); signatures from Ketho's retail annotations, untested

local _, ns = ...
local Capture, First = ns.Capture, ns.First

local WAIT = 5
local INVENTORY_SLOTS = 19
local MAJOR_FACTION_LEGACY = 2802
local SAMPLE_RAW = 5 -- full GetAchievementInfo records kept, the rest compact
local MAX_QUEST_TITLES = 2000

-- Vanilla spell ids, to be confirmed by C_Spell.GetSpellName below.
local CLASS_SPELLS = {
	{ id = 688, what = "Summon Imp" },
	{ id = 697, what = "Summon Voidwalker" },
	{ id = 712, what = "Summon Succubus" },
	{ id = 691, what = "Summon Felhunter" },
	{ id = 1122, what = "Inferno" },
	{ id = 18540, what = "Ritual of Doom" },
	{ id = 5784, what = "Summon Felsteed" },
	{ id = 23161, what = "Summon Dreadsteed" },
	{ id = 1515, what = "Tame Beast" },
	{ id = 883, what = "Call Pet" },
	{ id = 5149, what = "Beast Training" },
}

local probe
local running = false

local function Num(rec)
	local n = rec and First(rec)
	return type(n) == "number" and n or 0
end

---------------------------------------------------------------------------
-- Legacy: is it per account? Compare this section between two characters
-- of one account. GetAchievementInfo (retail): 1 id, 4 completed, 9 flags,
-- 13 wasEarnedByMe, 14 earnedBy. Flag 0x20000 is ACCOUNT_WIDE on retail.
---------------------------------------------------------------------------
local function StepLegacy(nextStep)
	local section = {
		numCompleted = Capture("GetNumCompletedAchievements"),
		track = Capture("C_MajorFactions.GetMajorFactionData", MAJOR_FACTION_LEGACY),
		trackProgression = Capture("C_MajorFactions.GetMajorFactionProgressionInfo", MAJOR_FACTION_LEGACY),
		raw = {},
		achievements = {},
		completed = 0,
		earnedByMe = 0,
		accountFlag = 0,
	}
	probe.legacy = section
	local cats = First(Capture("GetCategoryList"))
	if type(cats) ~= "table" then
		section.skipped = "GetCategoryList returned no table"
		return nextStep()
	end
	for _, catId in ipairs(cats) do
		for i = 1, Num(Capture("GetCategoryNumAchievements", catId, true)) do
			local rec = Capture("GetAchievementInfo", catId, i)
			local v = rec.values
			if v and type(v[1]) == "number" then
				if #section.raw < SAMPLE_RAW then
					section.raw[#section.raw + 1] = rec
				end
				local flags = type(v[9]) == "number" and v[9] or 0
				local accountWide = bit.band(flags, 0x20000) ~= 0
				section.achievements[#section.achievements + 1] = {
					id = v[1], completed = v[4], flags = v[9], byMe = v[13], earnedBy = v[14],
				}
				if v[4] == true then section.completed = section.completed + 1 end
				if v[13] == true then section.earnedByMe = section.earnedByMe + 1 end
				if accountWide then section.accountFlag = section.accountFlag + 1 end
			end
		end
	end
	nextStep()
end

---------------------------------------------------------------------------
-- Equipment Manager. Locations (retail): -1 missing, 0 empty, 1 ignored,
-- anything else decodes with EquipmentManager_GetLocationData. For each
-- decoded item we read its link (enchant and gems are in the link).
---------------------------------------------------------------------------
local function LinkFor(data)
	if type(data) ~= "table" or data.slot == nil then
		return nil
	end
	if data.isBags and data.bag ~= nil then
		return Capture("C_Container.GetContainerItemLink", data.bag, data.slot)
	end
	if data.isPlayer and not data.isBags then
		return Capture("GetInventoryItemLink", "player", data.slot)
	end
	return nil -- bank or another place: not readable away from the bank
end

local function StepEquipmentSets(nextStep)
	local section = {
		canUse = Capture("C_EquipmentSet.CanUseEquipmentSets"),
		num = Capture("C_EquipmentSet.GetNumEquipmentSets"),
		ids = Capture("C_EquipmentSet.GetEquipmentSetIDs"),
		sets = {},
	}
	probe.equipmentSets = section
	local ids = First(section.ids)
	if type(ids) == "table" then
		for _, setId in ipairs(ids) do
			local set = {
				id = setId,
				info = Capture("C_EquipmentSet.GetEquipmentSetInfo", setId),
				itemIds = Capture("C_EquipmentSet.GetItemIDs", setId),
				locations = Capture("C_EquipmentSet.GetItemLocations", setId),
				ignored = Capture("C_EquipmentSet.GetIgnoredSlots", setId),
				spec = Capture("C_EquipmentSet.GetEquipmentSetAssignedSpec", setId),
				slots = {},
			}
			local locations = First(set.locations)
			if type(locations) == "table" then
				for slot = 1, INVENTORY_SLOTS do
					local location = locations[slot]
					if type(location) == "number" and location > 1 then
						local dataRec = Capture("EquipmentManager_GetLocationData", location)
						set.slots[slot] = { location = location, data = dataRec, link = LinkFor(First(dataRec)) }
					elseif location ~= nil then
						set.slots[slot] = { location = location }
					end
				end
			end
			section.sets[#section.sets + 1] = set
		end
	end
	nextStep()
end

---------------------------------------------------------------------------
-- Resistances: worn total per school, and per item from C_Item.GetItemStats,
-- to see whether a gear set's resistances can be computed from its items.
---------------------------------------------------------------------------
local function StepResistances(nextStep)
	local section = { worn = {}, items = {} }
	for school = 0, 6 do
		section.worn[#section.worn + 1] = Capture("UnitResistance", "player", school)
	end
	for slot = 1, INVENTORY_SLOTS do
		local link = First(Capture("GetInventoryItemLink", "player", slot))
		if type(link) == "string" then
			section.items[#section.items + 1] = { slot = slot, link = link, stats = Capture("C_Item.GetItemStats", link) }
		end
	end
	probe.resistances = section
	nextStep()
end

---------------------------------------------------------------------------
-- Raid lockouts: RequestRaidInfo -> UPDATE_INSTANCE_INFO, then the saved
-- instances with every boss (GetSavedInstanceEncounterInfo).
---------------------------------------------------------------------------
local function ReadLockouts(section)
	section.num = Capture("GetNumSavedInstances")
	section.instances = {}
	for i = 1, Num(section.num) do
		local info = Capture("GetSavedInstanceInfo", i)
		local entry = { info = info, encounters = {} }
		local numEncounters = info.values and info.values[11]
		if type(numEncounters) == "number" then
			for e = 1, numEncounters do
				entry.encounters[e] = Capture("GetSavedInstanceEncounterInfo", i, e)
			end
		end
		section.instances[i] = entry
	end
	section.numWorldBosses = Capture("GetNumSavedWorldBosses")
	section.worldBosses = {}
	for i = 1, Num(section.numWorldBosses) do
		section.worldBosses[i] = Capture("GetSavedWorldBossInfo", i)
	end
end

local function StepLockouts(nextStep)
	local section = { request = Capture("RequestRaidInfo") }
	probe.lockouts = section
	ns.WaitFor("UPDATE_INSTANCE_INFO", WAIT, function(fired)
		section.eventFired = fired
		ReadLockouts(section)
		nextStep()
	end, nextStep)
end

---------------------------------------------------------------------------
-- Pets: the summoned pet (hunter: happiness, loyalty, training points),
-- the stable list, and which pet / demon spells are known (warlock demons).
---------------------------------------------------------------------------
local function StepPets(nextStep)
	local section = {
		exists = Capture("UnitExists", "pet"),
		hasPetUI = Capture("HasPetUI"),
		isActive = Capture("IsPetActive"),
		hasPetSpells = Capture("C_SpellBook.HasPetSpells"),
		spells = {},
	}
	probe.pets = section
	if First(section.exists) == true then
		section.name = Capture("UnitName", "pet")
		section.family = Capture("UnitCreatureFamily", "pet")
		section.level = Capture("UnitLevel", "pet")
		section.happiness = Capture("C_PetInfo.GetPetHappiness")
		section.loyalty = Capture("C_PetInfo.GetPetLoyalty")
		section.trainingPoints = Capture("C_PetInfo.GetPetTrainingPoints")
		section.talentTree = Capture("C_PetInfo.GetPetTalentTree")
		section.foodTypes = Capture("C_PetInfo.GetPetFoodTypes")
		section.experience = Capture("GetPetExperience")
		section.actions = {}
		for i = 1, 10 do
			section.actions[i] = Capture("GetPetActionInfo", i)
		end
	end
	section.stable = {
		atStableMaster = Capture("C_StableInfo.IsAtStableMaster"),
		numActive = Capture("C_StableInfo.GetNumActivePets"),
		numStable = Capture("C_StableInfo.GetNumStablePets"),
		numSlots = Capture("C_StableInfo.GetNumStableSlots"),
		active = Capture("C_StableInfo.GetActivePetList"),
		stabled = Capture("C_StableInfo.GetStabledPetList"),
		first = Capture("C_StableInfo.GetStablePetInfo", 1),
	}
	for _, spell in ipairs(CLASS_SPELLS) do
		section.spells[#section.spells + 1] = {
			id = spell.id,
			what = spell.what,
			name = Capture("C_Spell.GetSpellName", spell.id),
			known = Capture("C_SpellBook.IsSpellKnown", spell.id),
			isPlayerSpell = Capture("IsPlayerSpell", spell.id),
		}
	end
	nextStep()
end

---------------------------------------------------------------------------
-- Attunements: every completed quest id with its title (when the client
-- has it cached), so the attunement quests can be found by name. The first
-- few are also checked with the account-wide variant.
---------------------------------------------------------------------------
local function StepQuests(nextStep)
	local section = { all = nil, titles = {}, untitled = 0, onAccount = {} }
	probe.quests = section
	local rec = Capture("C_QuestLog.GetAllCompletedQuestIDs")
	section.allTypes = rec.types
	local ids = First(rec)
	if type(ids) ~= "table" then
		section.skipped = "GetAllCompletedQuestIDs returned no table"
		return nextStep()
	end
	section.count = #ids
	for i, id in ipairs(ids) do
		if i > MAX_QUEST_TITLES then
			section.truncated = true
			break
		end
		local title = First(Capture("C_QuestLog.GetTitleForQuestID", id))
		if type(title) == "string" and title ~= "" then
			section.titles[tostring(id)] = title
		else
			section.untitled = section.untitled + 1
			section.titles[tostring(id)] = false
		end
	end
	for i = 1, math.min(#ids, 5) do
		section.onAccount[i] = {
			character = Capture("C_QuestLog.IsQuestFlaggedCompleted", ids[i]),
			account = Capture("C_QuestLog.IsQuestFlaggedCompletedOnAccount", ids[i]),
		}
	end
	nextStep()
end

---------------------------------------------------------------------------
local function Keys(t)
	local list = {}
	for k in pairs(t) do
		list[#list + 1] = k
	end
	table.sort(list)
	return table.concat(list, ", ")
end

local function Summarize(node, out)
	if type(node) ~= "table" then
		return
	end
	if node.api then
		if node.missing then
			out.missing[node.api] = true
		elseif node.error then
			out.errors[node.api] = node.error
		end
		for _, t in pairs(node.types or {}) do
			if t == "secret" then
				out.secret[node.api] = true
			end
		end
	end
	for _, v in pairs(node) do
		Summarize(v, out)
	end
end

ns.commands.probe2 = function()
	if running then
		ns.Print("probe 2 is already running")
		return
	end
	if InCombatLockdown() then
		ns.Print("leave combat first")
		return
	end
	local version, build = GetBuildInfo()
	local _, class = UnitClass("player")
	-- Full "First Last", like the export (GetRealmName returns "" now).
	local first, last = UnitName("player")
	local key = (last and last ~= "") and (first .. " " .. last) or first
	probe = {
		meta = {
			addonVersion = ns.VERSION,
			startedAt = time(),
			character = key,
			class = class,
			level = UnitLevel("player"),
			build = version .. "." .. build,
		},
	}
	running = true
	ns.Print("probe 2: Legacy, gear sets, lockouts, pets, quests (a few seconds)...")
	ns.RunSteps({ StepLegacy, StepEquipmentSets, StepResistances, StepLockouts, StepPets, StepQuests }, function()
		probe.meta.finishedAt = time()
		local s = { missing = {}, errors = {}, secret = {} }
		Summarize(probe, s)
		probe.summary = s
		SoTCharacterSyncDB = SoTCharacterSyncDB or {}
		SoTCharacterSyncDB.probe2 = SoTCharacterSyncDB.probe2 or {}
		SoTCharacterSyncDB.probe2[key] = probe
		running = false
		local legacy, sets, lockouts, quests = probe.legacy, probe.equipmentSets, probe.lockouts, probe.quests
		ns.Print(("done. Legacy %d completed (%d by me, %d account flag), gear sets %d (can use: %s), lockouts %d, completed quests %s."):format(
			legacy.completed or 0, legacy.earnedByMe or 0, legacy.accountFlag or 0,
			#sets.sets, tostring(First(sets.canUse)), Num(lockouts.num), tostring(quests.count)))
		if next(s.missing) then ns.Print("missing: " .. Keys(s.missing)) end
		if next(s.errors) then ns.Print("errors: " .. Keys(s.errors)) end
		if next(s.secret) then ns.Print("secret values from: " .. Keys(s.secret)) end
		ns.Print("now /reload to save. Run it on a second character of this account too (Legacy).")
	end)
end
