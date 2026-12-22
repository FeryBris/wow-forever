-- SoT_EPGPDB, settings and who may change what.
--
-- EPGP is decided in game and the website only shows it (FOREVER_PLAN.old.md
-- > "EPGP: the addon decides, the website watches"):
--   * the ledger is append-only rows (Ledger.lua), each with a unique id -
--     the website's guild_epgp_entries.external_id, so uploading twice is safe;
--   * standings are sums of the rows; decay and undo are rows too;
--   * PR = EP / (GP + base GP); below min EP a player has no priority.
-- Officers (guild rank index <= settings.officerRank) write rows; every
-- client keeps the rows officers send (Sync.lua).

local _, ns = ...

ns.DEFAULTS = {
	baseGP = 50, -- PR = EP / (GP + baseGP)
	minEP = 0, -- below this EP a player shows no PR
	decayPct = 10,
	bossEP = 10, -- EP per boss kill unless the boss has its own value
	benchPct = 100, -- bench gets this % of boss EP
	gpBase = 4.83, -- GP = gpBase * 2^(ilvl/26 + quality - 4) * slot (Pricing.lua)
	officerRank = 1, -- guild rank index 0 (GM) .. this may award and change values
	autoBossEP = true,
	autoGP = true,
	-- GP % per RCLootCouncil response (button number); others 100 %, award
	-- reasons (Disenchant, Banking...) 0 %.
	-- BIS/Need 150 % (owner, 2026-12-22); an item on the winner's guild BiS
	-- list pays it whatever the button (Pricing:AwardPct).
	responses = { ["1"] = 150, ["2"] = 100, ["3"] = 100, ["4"] = 50 },
}

local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = copy(v)
	end
	return out
end

function ns.InitDB()
	SoT_EPGPDB = SoT.Adopt("SoTEPGPDB", SoT_EPGPDB, "entries") or {}
	local db = SoT_EPGPDB
	db.entries = db.entries or {}
	db.bossValues = db.bossValues or {} -- [boss name] = { value, by, t }
	db.itemValues = db.itemValues or {} -- [itemID] = { value, by, t }
	-- [alt] = { main, by, t }; main false = the link was removed. Synced like
	-- the values (Sync.lua); newest t wins.
	db.alts = db.alts or {}
	db.prefs = db.prefs or {} -- this account's own choices (Announce.lua), not synced
	db.settings = db.settings or {}
	for key, value in pairs(ns.DEFAULTS) do
		if db.settings[key] == nil then
			db.settings[key] = copy(value)
		end
	end
	db.settings.t = db.settings.t or 0
	ns.db = db
	-- Rows stored before Ledger:Valid existed that it would refuse.
	for id, row in pairs(db.entries) do
		if not ns.Ledger:Valid(row) then
			db.entries[id] = nil
			ns.droppedRows = (ns.droppedRows or 0) + 1
		end
	end
end

function ns.Settings()
	return ns.db.settings
end

-- Main / alt sharing: an alt's EP and GP are written under its main's name
-- (the row keeps the alt in `char`), so they share one standing. Only from
-- the link on - older rows stay where they were.
function ns.MainOf(name)
	name = ns.CanonicalName(name)
	local link = name and ns.db and ns.db.alts[name]
	if link and link.main then
		return link.main
	end
	return name
end

-- The alts linked to a main, sorted.
function ns.AltsOf(main)
	local out = {}
	for alt, link in pairs(ns.db.alts) do
		if link.main == main then
			out[#out + 1] = alt
		end
	end
	table.sort(out)
	return out
end

function ns.PlayerName()
	return ns.CanonicalName(ns.UnitFullName("player"))
end

-- Guild rank index of a member (0 = guild master), from the roster
-- (GetGuildRosterInfo: name, rankName, rankIndex - measured by SoTGuildSync).
function ns.RankIndex(name)
	name = ns.ShortName(name)
	if not name then
		return nil
	end
	local lower = name:lower()
	for i = 1, GetNumGuildMembers() or 0 do
		local member, _, rankIndex = GetGuildRosterInfo(i)
		if member and not ns.IsSecret(member, rankIndex) and ns.ShortName(member):lower() == lower then
			return rankIndex
		end
	end
	return nil
end

function ns.IsOfficer(name)
	local rank = ns.RankIndex(name or ns.PlayerName())
	return rank ~= nil and rank <= (ns.Settings().officerRank or 1)
end

function ns.IsGuildMaster(name)
	return ns.RankIndex(name or ns.PlayerName()) == 0
end

-- Callbacks when the ledger or settings change (window, voting frame).
local listeners = {}
function ns.OnChange(fn)
	listeners[#listeners + 1] = fn
end

function ns.Changed()
	ns.standingsCache = nil
	for _, fn in ipairs(listeners) do
		pcall(fn)
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("GUILD_ROSTER_UPDATE")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event, name)
	if event == "ADDON_LOADED" and name == "SoT_EPGP" then
		ns.InitDB()
		ns.Sync:Init()
		ns.LootCouncil:Init()
		ns.VotingPrice:Init()
		ns.Wants:Init()
		ns.Options:Init()
		ns.LootFix:Init()
		ns.LootEdit:Init()
	elseif event == "GUILD_ROSTER_UPDATE" then
		ns.RefreshRosterNames()
	elseif event == "PLAYER_LOGOUT" then
		ns.Export:Save()
	end
end)
