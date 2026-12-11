-- Raids and bosses SoTRaid knows, for the SoT window's pickers:
--   * learned: every raid it records (GetInstanceInfo's name, or one typed
--     for a raid by hand) and every boss kill (ENCOUNTER_END or by hand),
--     kept for good in SoTDB.raid.known[raid][boss] - unlike the raids
--     themselves (14 days);
--   * the Encounter Journal (/sotraid journal): EJ_* exist on Forever
--     (ForeverAPIDump), what they return there is untested - the command
--     saves it to SoTDB.raid.journal, and its raids join the lists.
-- Dungeon Journal (/dj) has Forever's dungeons but no raids yet; the website
-- only knows the old WotLK raids.

local _, SoT = ...
local ns = SoT.raid

local Known = {}
ns.Known = Known

local function clean(name)
	if type(name) ~= "string" or ns.IsSecret(name) then
		return nil
	end
	name = name:match("^%s*(.-)%s*$")
	return name ~= "" and name or nil
end

function Known:Raid(raid)
	raid = clean(raid)
	if raid then
		SoTDB.raid.known[raid] = SoTDB.raid.known[raid] or {}
	end
end

function Known:Boss(raid, boss)
	raid, boss = clean(raid), clean(boss)
	if raid and boss then
		self:Raid(raid)
		SoTDB.raid.known[raid][boss] = true
	end
end

-- Everything the stored raids already have.
function Known:Seed()
	local list = { SoTDB.raid.current }
	for _, raid in pairs(SoTDB.raid.records) do
		list[#list + 1] = raid
	end
	for _, raid in ipairs(list) do
		self:Raid(raid.zone)
		for _, boss in ipairs(raid.bosses or {}) do
			self:Boss(raid.zone, boss.name)
		end
	end
end

-- raid -> { boss = true }, learned and from the journal.
local function all()
	local out = {}
	local function add(raid, bosses)
		out[raid] = out[raid] or {}
		for boss in pairs(bosses) do
			out[raid][boss] = true
		end
	end
	for raid, bosses in pairs(SoTDB.raid.known) do
		add(raid, bosses)
	end
	for _, tier in ipairs(SoTDB.raid.journal and SoTDB.raid.journal.tiers or {}) do
		for _, instance in ipairs(tier.raids or {}) do
			local bosses = {}
			for _, encounter in ipairs(instance.bosses or {}) do
				bosses[encounter.name] = true
			end
			add(instance.name, bosses)
		end
	end
	return out
end

local function sorted(set)
	local list = {}
	for key in pairs(set) do
		list[#list + 1] = key
	end
	table.sort(list)
	return list
end

-- For SoTEPGP's pickers.
function SoTRaid_KnownRaids()
	return sorted(all())
end

-- The raid's bosses, and the other raids' bosses (sorted, without the raid's).
function SoTRaid_KnownBosses(raid)
	local known = all()
	local mine = known[raid or ""] or {}
	local others = {}
	for name, bosses in pairs(known) do
		if name ~= raid then
			for boss in pairs(bosses) do
				if not mine[boss] then
					others[boss] = true
				end
			end
		end
	end
	return sorted(mine), sorted(others)
end

-- /sotraid journal: what the Encounter Journal has, saved for a look
-- (SoTDB.raid.journal after /reload) - raids with their bosses, and how many
-- dungeons. Two ways, the second when the first finds no raid:
--   1. by tier: EJ_SelectTier(t), EJ_GetInstanceByIndex(index, isRaid) ->
--      instanceID. Forever reported 0 tiers (2026-12-05: "EJ_SelectTier
--      Invalid index 0"), and without a selected tier the list is empty -
--      so with 0 tiers it tries EJ_GetCurrentTier() as the tier;
--   2. by instance ID: EJ_GetInstanceInfo(id) for ids 1..SCAN_IDS - name and,
--      12th value, isRaid (doc) - no tier needed. The journal shows raids
--      the tier list doesn't give (owner, 2026-12-11).
-- Both read nothing until the journal is "open": the real journal window
-- calls C_EncounterJournal.OnOpen() (and InitalizeSelectedTier - Blizzard's
-- spelling) when shown; we do the same and OnClose() after (2026-12-11: by
-- ID found 0 instances, 0 errors - every EJ_GetInstanceInfo was empty).
-- Bosses: EJ_GetEncounterInfoByIndex(index, instanceID) -> name,
-- description, encounterID (takes the instance, no selection needed).
local SCAN_IDS = 3000

local function bossesOf(instanceID)
	local bosses = {}
	for b = 1, 50 do
		local ok, bossName, _, encounterID = pcall(EJ_GetEncounterInfoByIndex, b, instanceID)
		if not ok or not bossName then
			break
		end
		bosses[#bosses + 1] = { name = bossName, encounterID = encounterID }
	end
	return bosses
end

local function readTier(tierIndex)
	local tier = { index = tierIndex, name = tierIndex and EJ_GetTierInfo and EJ_GetTierInfo(tierIndex),
		raids = {}, dungeons = 0 }
	for index = 1, 100 do
		local instanceID = EJ_GetInstanceByIndex(index, true)
		if not instanceID then
			break
		end
		local name = EJ_GetInstanceInfo(instanceID)
		tier.raids[#tier.raids + 1] = { id = instanceID, name = name, bosses = bossesOf(instanceID) }
	end
	for index = 1, 200 do
		if not EJ_GetInstanceByIndex(index, false) then
			break
		end
		tier.dungeons = index
	end
	return tier
end

-- Every instance ID the journal knows, raids kept (way 2).
local function scanIds()
	local tier = { name = "by instance ID", raids = {}, dungeons = 0, sample = {}, failed = 0 }
	for id = 1, SCAN_IDS do
		local ok, name, _, _, _, _, _, _, _, _, _, _, isRaid = pcall(EJ_GetInstanceInfo, id)
		if not ok then
			tier.failed = tier.failed + 1
			tier.firstError = tier.firstError or tostring(name)
		end
		if ok and type(name) == "string" and name ~= "" and not ns.IsSecret(name) then
			if #tier.sample < 15 then
				tier.sample[#tier.sample + 1] = id .. "=" .. name .. " raid:" .. tostring(isRaid)
			end
			if isRaid == nil and EJ_SelectInstance and EJ_InstanceIsRaid then
				-- No 12th value on this client: ask after selecting it.
				if pcall(EJ_SelectInstance, id) then
					local okRaid, raid = pcall(EJ_InstanceIsRaid)
					isRaid = okRaid and raid or false
				end
			end
			if isRaid then
				tier.raids[#tier.raids + 1] = { id = id, name = name, bosses = bossesOf(id) }
			else
				tier.dungeons = tier.dungeons + 1
			end
		end
	end
	return tier
end

local function countRaids(tiers)
	local raids, bosses = 0, 0
	for _, tier in ipairs(tiers) do
		for _, instance in ipairs(tier.raids) do
			raids = raids + 1
			bosses = bosses + #instance.bosses
		end
	end
	return raids, bosses
end

function Known:Journal()
	if not (EJ_GetNumTiers and EJ_GetInstanceInfo and EJ_GetEncounterInfoByIndex) then
		ns.Print("this client has no Encounter Journal functions.")
		return
	end
	-- The journal's data may come with Blizzard_EncounterJournal (0 tiers
	-- before it loads, 2026-12-05).
	if (EJ_GetNumTiers() or 0) == 0 then
		local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
		if load then
			pcall(load, "Blizzard_EncounterJournal")
		end
	end
	local CEJ = C_EncounterJournal
	local opened = CEJ and CEJ.OnOpen and pcall(CEJ.OnOpen)
	if CEJ and CEJ.InitalizeSelectedTier then
		pcall(CEJ.InitalizeSelectedTier)
	end
	local result = { t = GetServerTime(), tiers = {}, numTiers = EJ_GetNumTiers() or 0, errors = {}, opened = opened and true or false }
	local current = EJ_GetCurrentTier and EJ_GetCurrentTier()
	result.currentTier = current

	-- Way 1: by tier.
	if EJ_SelectTier and EJ_GetInstanceByIndex then
		local ok, err = pcall(function()
			if result.numTiers > 0 then
				for tierIndex = 1, result.numTiers do
					EJ_SelectTier(tierIndex)
					result.tiers[#result.tiers + 1] = readTier(tierIndex)
				end
			elseif current and current > 0 then
				EJ_SelectTier(current)
				result.tiers[#result.tiers + 1] = readTier(current)
			else
				result.tiers[#result.tiers + 1] = readTier(nil)
			end
		end)
		if not ok then
			result.errors[#result.errors + 1] = "by tier: " .. tostring(err)
		end
		if current and current > 0 then
			pcall(EJ_SelectTier, current)
		end
	end

	-- Way 2: by instance ID, when way 1 found no raid.
	result.method = "tier"
	if countRaids(result.tiers) == 0 then
		local ok, tierOrErr = pcall(scanIds)
		if ok then
			result.tiers = { tierOrErr }
			result.method = "id"
		else
			result.errors[#result.errors + 1] = "by id: " .. tostring(tierOrErr)
		end
	end

	if opened and CEJ.OnClose then
		pcall(CEJ.OnClose)
	end

	-- Nothing at all: what Forever's own journal (/dj, the built-in
	-- ForeverDungeonJournal) leaves in _G, to find where its data lives.
	if countRaids(result.tiers) == 0 then
		result.globals = {}
		for key, value in pairs(_G) do
			if type(key) == "string" and (key:find("DungeonJournal") or key:find("^FDJ") or key:find("ForeverJournal")) then
				local info = key .. ":" .. type(value)
				if type(value) == "table" then
					local keys = {}
					for k in pairs(value) do
						if #keys >= 12 then
							break
						end
						keys[#keys + 1] = tostring(k)
					end
					info = info .. "{" .. table.concat(keys, ",") .. "}"
				end
				result.globals[#result.globals + 1] = info
			end
		end
		table.sort(result.globals)
	end

	-- What the journal says about where we stand (a raid or dungeon we're in).
	local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	if EJ_GetInstanceForMap and mapID then
		local ok, instanceID = pcall(EJ_GetInstanceForMap, mapID)
		result.here = { mapID = mapID, instanceID = ok and instanceID or tostring(instanceID) }
		if ok and instanceID and instanceID > 0 then
			result.here.name = EJ_GetInstanceInfo(instanceID)
			result.here.bosses = #bossesOf(instanceID)
		end
	end

	SoTDB.raid.journal = result
	local raids, bosses = countRaids(result.tiers)
	ns.Print("Encounter Journal (%s): %d raids, %d bosses (%d tiers reported, current %s)%s. Saved for SoT (/reload writes it).",
		result.method == "id" and "by instance ID" or "by tier", raids, bosses, result.numTiers, tostring(current),
		#result.errors > 0 and (" - " .. table.concat(result.errors, "; ")) or "")
	for _, tier in ipairs(result.tiers) do
		for _, instance in ipairs(tier.raids) do
			print(string.format("  %s: %s (%d bosses)", tostring(tier.name), tostring(instance.name), #instance.bosses))
		end
	end
	-- Diagnostics for when it finds nothing (saved too).
	local byId = result.method == "id" and result.tiers[1]
	if byId then
		print(string.format("  by ID: %d dungeons, %d failed calls%s", byId.dungeons, byId.failed,
			byId.firstError and (" (" .. byId.firstError .. ")") or ""))
		if #byId.sample > 0 then
			print("  first instances: " .. table.concat(byId.sample, ", "))
		end
	end
	if result.globals and #result.globals > 0 then
		print("  journal globals: " .. table.concat(result.globals, "  "))
	end
	print(string.format("  journal opened (C_EncounterJournal.OnOpen): %s", tostring(result.opened)))
	if result.here then
		print(string.format("  here: map %s -> journal instance %s %s (%s bosses)", tostring(result.here.mapID),
			tostring(result.here.instanceID), tostring(result.here.name), tostring(result.here.bosses)))
	end
end
