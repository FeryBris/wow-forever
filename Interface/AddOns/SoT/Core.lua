-- SoT: the guild addon every member runs. Its parts keep their own private
-- namespace, so their helpers (Print, IsSecret...) don't clash:
--   SoT.chars - character sync (Characters\, was SoTCharacterSync)
--   SoT.raid  - names and secret values, inviting the signups, a warning when
--               nobody records the raid (Raid\)
-- Officer and guild master parts are separate addons that need this one:
-- SoT_EPGP (raid recording into SoT.raid, EPGP, loot, the SoT window) and
-- SoT_Guild (the guild export, gear of members near you). The only thing a
-- member's SoT sends to the website is their own characters (owner,
-- 2026-12-19). SoT_Logs turns the combat log on, by itself.
--
-- Saved data: SoTDB = { chars = {...}, raid = {...} }. The old addons'
-- folders stay as empty stubs that only load their saved data, which SoT
-- takes over once (SoT.Adopt).

local _, SoT = ...
_G.SoT = SoT

-- Hardcoded, not read from the TOC: the client caches TOC metadata until a
-- full restart, so after /reload it would report a stale version.
SoT.VERSION = "1.23.0"

-- The parts see the shared helpers (EncodeJSON...) through their namespace.
local shared = { __index = SoT }
SoT.chars = setmetatable({}, shared)
SoT.raid = setmetatable({}, shared)

-- Replaced by the saved table when the game loads it (before ADDON_LOADED).
SoTDB = {}

local function print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0SoT|r: " .. tostring(msg))
end
SoT.Print = print

-- The old addon's saved table (global `oldName`, loaded by its stub folder),
-- once: when it holds data and `current` doesn't. `key` names the table that
-- holds the real data (ledger entries, raids, characters): defaults the new
-- addon already wrote don't count, so the stub can be added afterwards too.
-- The old global keeps only a marker, so the data isn't saved twice.
-- Returns the table to use.
local function hasData(t, key)
	return type(t) == "table" and type(t[key]) == "table" and next(t[key]) ~= nil
end

function SoT.Adopt(oldName, current, key)
	local old = _G[oldName]
	if type(old) ~= "table" or old.movedToSoT or not hasData(old, key) then
		return current
	end
	if hasData(current, key) then
		return current
	end
	_G[oldName] = { movedToSoT = time() }
	print(oldName .. " moved into SoT; the old addon's folder can be deleted.")
	return old
end

-- Registered first (Core.lua loads before the parts), so this runs before
-- the parts' own ADDON_LOADED handlers fill their tables in.
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, _, name)
	if name ~= "SoT" then
		return
	end
	frame:UnregisterEvent("ADDON_LOADED")
	SoTDB = SoTDB or {}
	SoTDB.chars = SoT.Adopt("SoTCharacterSyncDB", SoTDB.chars, "characters") or {}
	SoTDB.raid = SoT.Adopt("SoTRaidDB", SoTDB.raid, "records") or {}
end)

---------------------------------------------------------------------------
-- /sot: one command for every part. SoT.commands[word] = fn(rest) - the
-- parts add theirs (raid, chars, epgp, guild); SoT.OpenWindow(tab) (the
-- council's window) comes with SoT_EPGP; without it /sot is the members'
-- (Window\Window.lua). It returns false for a tab it doesn't have.
---------------------------------------------------------------------------
SoT.commands = {}

local function help()
	print("version " .. SoT.VERSION)
	if SoT.OpenWindow then
		print("  /sot - the council's window; /sot raids | loot | epgp | attendance | logs - that tab")
		print("  /sot me - your own window: your character, BiS lists, the guild (EPGP, loot, raids), settings")
	else
		print("  /sot - the SoT window: your character, BiS lists, the guild (EPGP, loot, raids), settings")
	end
	print("  /sot signups | settings - that tab")
	print("  /sot minimap - the minimap icon on or off")
	if SoT.commands.raid then
		print("  /sot raid ... - raid recording (same as /sotraid); /sot config - its settings")
	end
	print("  /sot chars ... - character sync (same as /sotchar)")
	print("  /sot bis - the guild's BiS lists (also /sotbis, /bis); /sot bis on | off - on item tooltips")
	if SoT.commands.epgp then
		print("  /sot epgp ... - EPGP (same as /sotepgp)")
	end
	if SoT.commands.guild then
		print("  /sot guild ... - guild export (same as /sotguild)")
	end
	if SoT.commands.inspect then
		print("  /sot inspect [on | off] - read the gear of guild members near you, for the website")
	end
end

SoT.commands.help = help

SLASH_SOT1 = "/sot"
SlashCmdList.SOT = function(input)
	local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	command = command:lower()
	local fn = SoT.commands[command]
	if fn then
		fn(rest)
	elseif command == "" and not SoT.OpenWindow then
		SoT.window:Toggle()
	elseif SoT.OpenWindow and SoT.OpenWindow(command ~= "" and command or nil) then
		return
	else
		help()
	end
end
