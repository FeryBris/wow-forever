-- Shared helpers: secret values, names, item links (as SoT Raid\Util.lua).

local _, ns = ...

-- SoT's JSON encoder (SoT\Json.lua).
ns.EncodeJSON = SoT.EncodeJSON

ns.PREFIX = "|cff69ccf0SoT EPGP|r"

function ns.Print(fmt, ...)
	print(ns.PREFIX .. " " .. string.format(fmt, ...))
end

-- 12.0 secret values (FOREVER_PLAN.md > Client facts): never compute with one.
function ns.IsSecret(...)
	if not issecretvalue then
		return false
	end
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then
			return true
		end
	end
	return false
end

-- Strips a "-Realm" suffix (GetRaidRosterInfo, addon message senders).
function ns.ShortName(name)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	return (name:gsub("%-.*$", ""))
end

-- "First Last" for a group unit: on Forever UnitName returns the first name
-- and the surname separately (measured for "player" by SoTCharacterSync;
-- RCLootCouncil's Forever port reads every unit this way).
function ns.UnitFullName(unit)
	local first, last = UnitName(unit)
	if ns.IsSecret(first, last) or not first or first == "" then
		return nil
	end
	if last and last ~= "" then
		return first .. " " .. last
	end
	return first
end

-- The guild roster's spelling of a name ("Blue Black"), matched without
-- case: RCLootCouncil and chat may hand us another casing.
local rosterNames
function ns.RefreshRosterNames()
	rosterNames = {}
	local count = GetNumGuildMembers() or 0
	for i = 1, count do
		local name = GetGuildRosterInfo(i)
		if name and not ns.IsSecret(name) then
			local short = ns.ShortName(name)
			if short then
				rosterNames[short:lower()] = short
			end
		end
	end
end

function ns.CanonicalName(name)
	local short = ns.ShortName(name)
	if not short then
		return nil
	end
	if not rosterNames then
		ns.RefreshRosterNames()
	end
	return rosterNames[short:lower()] or short
end

function ns.IsGuildMember(name)
	if not rosterNames then
		ns.RefreshRosterNames()
	end
	local short = ns.ShortName(name)
	return short ~= nil and rosterNames[short:lower()] ~= nil
end

function ns.ItemIdFromLink(link)
	if type(link) ~= "string" then
		return nil
	end
	return tonumber(link:match("item:(%d+)"))
end

function ns.ItemNameFromLink(link)
	if type(link) ~= "string" then
		return nil
	end
	return link:match("|h%[(.-)%]|h")
end

-- Quality from the link's colour, so an item the client hasn't cached yet
-- still has one (C_Item.GetItemInfo returns nil until it has).
local QUALITY_BY_COLOR = {
	["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3,
	["a335ee"] = 4, ["ff8000"] = 5, ["e6cc80"] = 6, ["00ccff"] = 7,
}

function ns.ItemQualityFromLink(link)
	if type(link) ~= "string" then
		return nil
	end
	-- Newer retail clients colour links by quality ("|cnIQ4:"), older ones by hex.
	local iq = link:match("|cnIQ(%d+):")
	if iq then
		return tonumber(iq)
	end
	local color = link:match("|c%x%x(%x%x%x%x%x%x)")
	return color and QUALITY_BY_COLOR[color:lower()] or nil
end

-- The game's max level: GetMaxPlayerLevel, else the MAX_PLAYER_LEVEL
-- constant (GuildArmory's Compat.GetMaxPlayerLevel; Forever: 60).
function ns.MaxLevel()
	if GetMaxPlayerLevel then
		local ok, level = pcall(GetMaxPlayerLevel)
		if ok and type(level) == "number" and level > 0 then
			return level
		end
	end
	if type(MAX_PLAYER_LEVEL) == "number" and MAX_PLAYER_LEVEL > 0 then
		return MAX_PLAYER_LEVEL
	end
	return 60
end

function ns.Count(t)
	local n = 0
	for _ in pairs(t or {}) do
		n = n + 1
	end
	return n
end
