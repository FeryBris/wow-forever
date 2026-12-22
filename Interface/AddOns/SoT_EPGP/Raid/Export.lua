-- What SoT Companion uploads (POST /api/companion/raids/sync):
--
--   SoTDB.raid.raids["<start>"] = { capturedAt, raidJson, lootJson }
--
-- the same shape SoTRaidLootSync (WotLK) saved, so the Companion and the
-- website read it the same way. raidJson is HeadCount's export (RaidImport),
-- lootJson RCLootCouncil's (LootImport). The raid itself stays in
-- SoTDB.raid.records, so both can be rebuilt (RefreshRecent).

local SoT = _G.SoT
local ns = SoT.raid
if ns.Export then
	return -- SoT before 1.22.0 brings its own
end

local KEEP_DAYS = 14
local REFRESH_DAYS = 2
-- RCLootCouncil awards this long before the first or after the last
-- moment we saw the raid still belong to it (handing out loot at the end).
local LOOT_BEFORE = 10 * 60
local LOOT_AFTER = 2 * 60 * 60

-- LootImport stores responseId as the website's response index
-- (LootResponseSeeder): 0 Disenchant, 9 Banking, 10 ML / Roll. RCLootCouncil
-- writes award reasons as their position (1, 2, 3...), which would collide
-- with the buttons', and non-button responses as text ("BONUSROLL").
local REASON_INDEX = { disenchant = 0, banking = 9 }
local ML_ROLL = 10

local Export = {}
ns.Export = Export

local SEGMENT_NOTES = { raid = "Raid list", bench = "Wait list", offline = "Offline" }

local function playersJson(raid)
	local list = {}
	for name, player in pairs(raid.players) do
		local durations = { raid = 0, bench = 0, offline = 0 }
		local attendance = {}
		for _, segment in ipairs(player.segments) do
			durations[segment.kind] = (durations[segment.kind] or 0) + (segment.e - segment.s)
			attendance[#attendance + 1] = {
				note = SEGMENT_NOTES[segment.kind] or segment.kind,
				start = ns.HeadCountDate(segment.s),
				["end"] = ns.HeadCountDate(segment.e),
			}
		end
		local last = player.segments[#player.segments]
		local benched = last ~= nil and last.kind == "bench"
		list[#list + 1] = {
			name = name,
			class = player.class or "",
			guild = player.guild or "",
			race = player.race or "",
			sex = player.sex or "",
			level = player.level or "",
			raidDuration = durations.raid,
			waitDuration = durations.bench,
			offlineDuration = durations.offline,
			-- RaidImport: waitlist.status is "benched" - only someone who
			-- ended the raid on the bench.
			waitlist = { status = benched, start = "", note = "" },
			attendance = attendance,
		}
	end
	table.sort(list, function(a, b)
		return a.name < b.name
	end)
	return list
end

function Export:RaidJson(raid)
	local bosses = {}
	for _, boss in ipairs(raid.bosses) do
		bosses[#bosses + 1] = {
			name = boss.name,
			zone = raid.zone,
			difficulty = boss.difficulty,
			encounterId = boss.encounterID,
			time = ns.HeadCountDate(boss.t),
			players = boss.players,
		}
	end
	-- Every pull, a kill or a wipe (Tracker: ENCOUNTER_START / _END). An
	-- open one (the raid ended mid-fight) has no end and no result.
	local pulls = {}
	for _, pull in ipairs(raid.pulls or {}) do
		pulls[#pulls + 1] = {
			encounterId = pull.encounterID,
			name = pull.name,
			difficultyId = pull.difficultyID,
			groupSize = pull.groupSize,
			start = pull.s and ns.HeadCountDate(pull.s) or nil,
			startUnix = pull.s,
			["end"] = pull.e and ns.HeadCountDate(pull.e) or nil,
			endUnix = pull.e,
			success = pull.success,
			players = pull.players,
		}
	end
	local loot = {}
	for _, item in ipairs(raid.loot) do
		loot[#loot + 1] = {
			id = item.id,
			name = item.name,
			looter = item.looter,
			source = item.source,
			zone = item.zone,
			time = ns.HeadCountDate(item.t),
			rarity = item.quality,
			quantity = 1,
		}
	end
	return ns.EncodeJSON({
		generatedFrom = "SoTRaid",
		version = SoT.VERSION,
		-- "raid" or "dungeon" (older exports have none: a raid).
		kind = raid.kind or "raid",
		instanceId = raid.instanceID,
		zone = raid.zone,
		difficulty = raid.difficulty,
		start = ns.HeadCountDate(raid.start),
		["end"] = ns.HeadCountDate(raid.finish or raid.lastSeen),
		players = playersJson(raid),
		bossKills = bosses,
		pulls = pulls,
		loot = loot,
	})
end

-- RCLootCouncil keeps its loot history in RCLootCouncilLootDB.factionrealm
-- ["<faction> - <realm>"][playerName] = { entries } (core.lua
-- GetHistoryDB). An entry's id is "<server time>-<counter>"
-- (ml_core.lua TrackAndLogLoot), so it says when the item was awarded.
local function historyEntries()
	local db = RCLootCouncilLootDB
	if type(db) ~= "table" or type(db.factionrealm) ~= "table" then
		return {}
	end
	local out = {}
	for _, players in pairs(db.factionrealm) do
		if type(players) == "table" then
			for name, entries in pairs(players) do
				if type(entries) == "table" then
					for _, entry in ipairs(entries) do
						local t = type(entry.id) == "string" and tonumber(entry.id:match("^(%d+)"))
						if t then
							out[#out + 1] = { name = name, entry = entry, t = t }
						end
					end
				end
			end
		end
	end
	return out
end

local function responseIndex(entry)
	if entry.isAwardReason then
		local text = tostring(entry.response or ""):lower()
		for key, index in pairs(REASON_INDEX) do
			if text:find(key) then
				return index
			end
		end
		return ML_ROLL
	end
	return tonumber(entry.responseID) or ML_ROLL
end

function Export:LootJson(raid)
	local from = raid.start - LOOT_BEFORE
	local to = (raid.finish or raid.lastSeen or raid.start) + LOOT_AFTER
	local byPlayer = {}
	local order = {}
	-- Below the recording's quality (epic) the website keeps no loot: greens
	-- and blues RCLootCouncil auto-awards to the disenchanter stay out.
	local minQuality = SoTDB.raid.settings.minQuality or 4
	for _, row in ipairs(historyEntries()) do
		local quality = ns.ItemQualityFromLink(row.entry.lootWon)
		if row.t >= from and row.t <= to and ns.ItemIdFromLink(row.entry.lootWon)
			and (not quality or quality >= minQuality) then
			local name = ns.CanonicalName(row.name)
			if not byPlayer[name] then
				byPlayer[name] = { name = name, loot = {} }
				order[#order + 1] = name
			end
			local entry = row.entry
			local loot = byPlayer[name].loot
			loot[#loot + 1] = {
				id = entry.id,
				itemId = ns.ItemIdFromLink(entry.lootWon),
				name = ns.ItemNameFromLink(entry.lootWon),
				replacedItemId = ns.ItemIdFromLink(entry.itemReplaced1),
				response = entry.response,
				responseId = responseIndex(entry),
				isAwardReason = entry.isAwardReason and true or false,
				votes = tonumber(entry.votes),
				boss = entry.boss,
				instance = entry.instance,
				note = entry.note,
				owner = entry.owner and ns.CanonicalName(entry.owner) or nil,
				date = ns.RCDate(row.t),
				time = ns.RCTime(row.t),
			}
		end
	end
	-- Items handed out by hand in the SoT window, as RCLootCouncil awards.
	for _, award in ipairs(raid.awards or {}) do
		local itemId = ns.ItemIdFromLink(award.link)
		if itemId and award.winner then
			local name = award.winner
			if not byPlayer[name] then
				byPlayer[name] = { name = name, loot = {} }
				order[#order + 1] = name
			end
			local loot = byPlayer[name].loot
			loot[#loot + 1] = {
				id = award.id,
				itemId = itemId,
				name = ns.ItemNameFromLink(award.link),
				response = award.response,
				responseId = tonumber(award.responseId) or ML_ROLL,
				isAwardReason = false,
				boss = award.boss,
				instance = raid.zone,
				note = "by hand",
				date = ns.RCDate(award.t),
				time = ns.RCTime(award.t),
			}
		end
	end
	-- Enchanting materials for the guild bank (Tracker's banking), as
	-- RCLootCouncil's Banking: the website gives them to the guild bank.
	for j, item in ipairs(raid.loot or {}) do
		if item.banking and item.looter and not item.claimedBy and not item.awardId then
			local name = item.looter
			if not byPlayer[name] then
				byPlayer[name] = { name = name, loot = {} }
				order[#order + 1] = name
			end
			local loot = byPlayer[name].loot
			loot[#loot + 1] = {
				id = string.format("b%d-%d", item.t or 0, j),
				itemId = item.id,
				name = item.name,
				response = "Banking",
				responseId = REASON_INDEX.banking,
				isAwardReason = true,
				boss = item.source,
				instance = raid.zone,
				date = ns.RCDate(item.t),
				time = ns.RCTime(item.t),
			}
		end
	end
	if #order == 0 then
		return nil
	end
	table.sort(order)
	local list = {}
	for _, name in ipairs(order) do
		list[#list + 1] = byPlayer[name]
	end
	return ns.EncodeJSON(list)
end

function Export:Save(raid)
	SoTDB.raid.records[raid.id] = raid
	SoTDB.raid.raids[raid.id] = {
		capturedAt = time(),
		raidJson = self:RaidJson(raid),
		lootJson = self:LootJson(raid),
	}
end

-- Rebuilds the loot export of the raids from the last REFRESH_DAYS.
function Export:RefreshRecent()
	local since = GetServerTime() - REFRESH_DAYS * 86400
	for id, raid in pairs(SoTDB.raid.records) do
		local saved = SoTDB.raid.raids[id]
		if saved and raid.start >= since then
			saved.lootJson = self:LootJson(raid)
		end
	end
end

-- Old raids are long uploaded: keep two weeks.
function Export:Prune()
	local before = GetServerTime() - KEEP_DAYS * 86400
	for id, raid in pairs(SoTDB.raid.records) do
		if (raid.start or 0) < before then
			SoTDB.raid.records[id] = nil
			SoTDB.raid.raids[id] = nil
		end
	end
	for id in pairs(SoTDB.raid.raids) do
		if not SoTDB.raid.records[id] then
			SoTDB.raid.raids[id] = nil
		end
	end
end
