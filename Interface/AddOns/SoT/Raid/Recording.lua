-- Is anyone recording this raid? The recording is in SoT_EPGP (1.6.0+), the
-- council's; with nobody who has it in the raid nothing reaches the website,
-- and nobody would notice (owner, 2026-12-19).
--
-- In a guild raid inside a raid instance, the leader, the assistants and the
-- guild's officers ask the raid over the addon channel ("?"); whoever records
-- answers ("!"). No answer: a warning, again every AGAIN seconds until someone
-- does. Nothing is asked during chat messaging lockdown, when no answer could
-- come.
--
-- APIs: C_ChatInfo.RegisterAddonMessagePrefix / SendAddonMessage (doc; used the
-- same way by AceComm in SoT\Libs' users), C_GuildInfo.IsGuildOfficer (doc),
-- RaidNotice_AddMessage (the game's own raid warning text; pcall).

local _, SoT = ...
local L = SoT.L
local ns = SoT.raid

local PREFIX = "SoTRec"
local TICK = 15
local FIRST = 45 -- seconds after entering: the others load in, rosters arrive
local WAIT = 10 -- for the answers
local AGAIN = 10 * 60
local GUILD_SHARE = 0.5 -- as SoT_EPGP's Raid\Tracker.lua

local Recording = {}
ns.Recording = Recording

local nextAsk, warnAt -- GetTime(); nextAsk nil: not in a guild raid

local function iRecord()
	local raid = ns.Tracker and SoTDB.raid and SoTDB.raid.current
	return raid ~= nil and raid.kind ~= "dungeon"
end

local function locked()
	return C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

local function send(text)
	pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, "RAID")
end

local function inGuildRaid()
	local _, instanceType = GetInstanceInfo()
	if instanceType ~= "raid" or not IsInRaid() then
		return false
	end
	-- Only SoT_EPGP keeps the roster fresh, and this is for raids without it.
	if C_GuildInfo.GuildRoster then
		C_GuildInfo.GuildRoster()
	end
	ns.RefreshRosterNames()
	local total, guild = 0, 0
	for name in pairs(ns.Invite:InGroup()) do
		total = total + 1
		guild = guild + (ns.IsGuildMember(name) and 1 or 0)
	end
	return total > 0 and guild >= total * GUILD_SHARE
end

local function inCharge()
	return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
		or C_GuildInfo.IsGuildOfficer ~= nil and C_GuildInfo.IsGuildOfficer()
end

local function warn()
	ns.Print(L("nobody is recording this raid: no attendance or loot will reach the website. A council member needs SoT_EPGP 1.6.0 or newer%s."),
		ns.Tracker and L("; you have it - type /sot raid start") or "")
	if RaidNotice_AddMessage and RaidWarningFrame then
		pcall(RaidNotice_AddMessage, RaidWarningFrame, L("SoT: nobody is recording this raid"), ChatTypeInfo and ChatTypeInfo.RAID_WARNING)
	end
end

function Recording:Check()
	if not inGuildRaid() then
		nextAsk, warnAt = nil, nil
		return
	end
	local now = GetTime()
	nextAsk = nextAsk or now + FIRST
	if iRecord() then
		warnAt = nil
	elseif warnAt and locked() then
		nextAsk, warnAt = now, nil -- the answer couldn't come: ask again after
	elseif warnAt and now >= warnAt then
		warnAt = nil
		warn()
	elseif not warnAt and now >= nextAsk and inCharge() and not locked() then
		nextAsk, warnAt = now + AGAIN, now + WAIT
		send("?")
	end
end

function Recording:OnMessage(text)
	if ns.IsSecret(text) then
		warnAt = nil -- can't be read, so nobody can be accused
	elseif text == "!" then
		warnAt = nil
	elseif text == "?" and iRecord() then
		send("!")
	end
end

C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, event, prefix, text)
	if event == "CHAT_MSG_ADDON" and not ns.IsSecret(prefix) and prefix == PREFIX then
		Recording:OnMessage(text)
	end
end)
C_Timer.NewTicker(TICK, function()
	Recording:Check()
end)
