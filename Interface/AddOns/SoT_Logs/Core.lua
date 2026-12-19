-- SoT_Logs: the combat log on inside raids and dungeons, so SoT Companion can
-- read the fights from WoWCombatLog (ENCOUNTER_START / ENCOUNTER_END). Its own
-- addon, so a member decides by installing it (owner, 2026-12-19; until
-- SoT 1.21 it was a setting of SoT).
--
-- Advanced logging too: the Companion and the website read that format. Never
-- turned off here - another addon or /combatlog may want it on (the Companion
-- only records while the log says it's inside an instance).
-- LoggingCombat / SetCVar: doc, used the same way by EllesmereUIQoL's
-- AutoLogging on Forever.

local CHECK_EVERY = 60 -- seconds: turned off by hand or by another addon

-- Said once per visit: right after LoggingCombat(true) the game can still
-- answer false, so the login, zone and tick checks each turned it on again
-- and said it three times on entering a dungeon.
local announced = false

local function Check()
	local _, instanceType = GetInstanceInfo()
	if not (instanceType == "party" or (instanceType == "raid" and IsInRaid())) then
		announced = false
		return
	end
	if GetCVar("advancedCombatLogging") ~= "1" then
		SetCVar("advancedCombatLogging", 1)
	end
	if LoggingCombat() then
		return
	end
	LoggingCombat(true)
	if not announced then
		announced = true
		DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0SoT Logs|r: combat log on, for SoT Companion.")
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:SetScript("OnEvent", Check)
C_Timer.NewTicker(CHECK_EVERY, Check)
