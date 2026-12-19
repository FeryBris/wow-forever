-- Raids and bosses SoTRaid knows, for the SoT window's pickers:
--   * learned: every raid it records (GetInstanceInfo's name, or one typed
--     for a raid by hand) and every boss kill (ENCOUNTER_END or by hand),
--     kept for good in SoTDB.raid.known[raid][boss] - unlike the raids
--     themselves (14 days);
--   * Forever's Dungeon Journal addon (/dj, ForeverDungeonJournal, shipped
--     with the client): its raids and their bosses in order, read live from
--     ForeverDungeonJournal_NS.RAIDS = { { key, page = raid name, size,
--     bosses = { names } } } (Systems/Raids.lua). The game's Encounter
--     Journal (EJ_*) gives nothing on Forever, even opened (2026-12-11), so
--     /sot raid journal is gone (owner: "just use data from addon dungeon
--     journal").

local SoT = _G.SoT
local ns = SoT.raid
if ns.Known then
	return -- SoT before 1.22.0 brings its own
end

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

-- Everything the stored raids already have. (Also drops what the removed
-- /sot raid journal saved.)
function Known:Seed()
	SoTDB.raid.journal = nil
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

-- The Dungeon Journal addon's raids: { { name, size, bosses = { names } } },
-- empty when it isn't loaded or its data changed shape.
function Known:DungeonJournalRaids()
	local fdj = _G.ForeverDungeonJournal_NS
	local list = {}
	if type(fdj) ~= "table" or type(fdj.RAIDS) ~= "table" then
		return list
	end
	for _, raid in ipairs(fdj.RAIDS) do
		local name = type(raid) == "table" and clean(raid.page)
		if name then
			local bosses = {}
			for _, boss in ipairs(type(raid.bosses) == "table" and raid.bosses or {}) do
				boss = clean(boss)
				if boss then
					bosses[#bosses + 1] = boss
				end
			end
			list[#list + 1] = { name = name, size = tonumber(raid.size), bosses = bosses }
		end
	end
	return list
end

-- raid -> { boss = true }, learned and from the Dungeon Journal.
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
	for _, raid in ipairs(Known:DungeonJournalRaids()) do
		local bosses = {}
		for _, boss in ipairs(raid.bosses) do
			bosses[boss] = true
		end
		add(raid.name, bosses)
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

-- Loot from the Dungeon Journal addon: its raid pages (FDJ.DB[raid].bosses
-- = { { name, loot = { { itemID, name, slot, quality } } } }, built when it
-- loads; "Trash Drops" is the trash). For SoTEPGP's item pickers: the
-- boss's loot, or with no boss (or one the journal doesn't have) every
-- boss of the raid. Returns { { boss, items = { { id, name, slot, quality } } } };
-- items without an ID yet (0, "not on Forever yet") are left out.
function SoTRaid_KnownLoot(raid, boss)
	local fdj = _G.ForeverDungeonJournal_NS
	local page = type(fdj) == "table" and type(fdj.DB) == "table" and clean(raid) and fdj.DB[clean(raid)]
	if type(page) ~= "table" or not page.raidPage or type(page.bosses) ~= "table" then
		return {}
	end
	local function lootOf(entry)
		local items = {}
		for _, item in ipairs(type(entry.loot) == "table" and entry.loot or {}) do
			local id = type(item) == "table" and tonumber(item[1])
			if id and id > 0 and type(item[2]) == "string" then
				items[#items + 1] = { id = id, name = item[2], slot = item[3], quality = tonumber(item[4]) }
			end
		end
		return items
	end
	local groups = {}
	boss = clean(boss)
	for _, entry in ipairs(page.bosses) do
		if type(entry) == "table" and not entry.recipeTab and type(entry.name) == "string" then
			local name = entry.trash and "Trash" or entry.name
			if not boss or boss == entry.name or (entry.trash and boss == "Trash") then
				local items = lootOf(entry)
				if #items > 0 then
					groups[#groups + 1] = { boss = name, items = items }
				end
			end
		end
	end
	if boss and #groups == 0 then
		return SoTRaid_KnownLoot(raid, nil)
	end
	return groups
end
