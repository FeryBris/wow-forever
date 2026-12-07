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
-- dungeons. EJ_GetInstanceByIndex(index, isRaid) -> instanceID;
-- EJ_GetInstanceInfo(id) -> name, ...; EJ_GetEncounterInfoByIndex(index,
-- instanceID) -> name, description, encounterID, ... (doc; untested here).
function Known:Journal()
	if not (EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex and EJ_GetEncounterInfoByIndex) then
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
	local result = { t = GetServerTime(), tiers = {}, numTiers = EJ_GetNumTiers() or 0 }
	local function readTier(tierIndex)
		local tier = { index = tierIndex, name = tierIndex and EJ_GetTierInfo and EJ_GetTierInfo(tierIndex),
			raids = {}, dungeons = 0 }
		for index = 1, 100 do
			local instanceID = EJ_GetInstanceByIndex(index, true)
			if not instanceID then
				break
			end
			local name = EJ_GetInstanceInfo(instanceID)
			local instance = { id = instanceID, name = name, bosses = {} }
			for b = 1, 50 do
				local bossName, _, encounterID = EJ_GetEncounterInfoByIndex(b, instanceID)
				if not bossName then
					break
				end
				instance.bosses[#instance.bosses + 1] = { name = bossName, encounterID = encounterID }
			end
			tier.raids[#tier.raids + 1] = instance
		end
		for index = 1, 200 do
			if not EJ_GetInstanceByIndex(index, false) then
				break
			end
			tier.dungeons = index
		end
		result.tiers[#result.tiers + 1] = tier
	end
	local ok, err = pcall(function()
		local current = EJ_GetCurrentTier and EJ_GetCurrentTier()
		if result.numTiers == 0 then
			-- No tiers: whatever the journal gives without selecting one.
			readTier(nil)
		end
		for tierIndex = 1, result.numTiers do
			EJ_SelectTier(tierIndex)
			readTier(tierIndex)
		end
		if current and current > 0 then
			EJ_SelectTier(current)
		end
	end)
	if not ok then
		result.error = tostring(err)
	end
	SoTDB.raid.journal = result
	local raids, bosses = 0, 0
	for _, tier in ipairs(result.tiers) do
		for _, instance in ipairs(tier.raids) do
			raids = raids + 1
			bosses = bosses + #instance.bosses
		end
	end
	ns.Print("Encounter Journal: %d tiers (%d reported), %d raids, %d bosses%s. Saved for SoT (/reload writes it).",
		#result.tiers, result.numTiers, raids, bosses, result.error and (" - error: " .. result.error) or "")
	for _, tier in ipairs(result.tiers) do
		for _, instance in ipairs(tier.raids) do
			print(string.format("  %s: %s (%d bosses)", tostring(tier.name), tostring(instance.name), #instance.bosses))
		end
	end
end
