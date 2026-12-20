-- Announcements: what this client does (EP, GP, awards, edits, undo) goes
-- to the chat chosen in the options' Announcements tab. Per account, not
-- synced (SoT_EPGPDB.prefs). Always printed here too.
--
--   loot   - GP for an awarded item (RCLootCouncil or by hand): raid chat
--   action - EP / GP given, award edits, decay: officer chat
--   undo   - undo and removals: officer chat
--   raid   - SoTRaid's raid events (recording started, finished, boss
--            killed; ns.RaidEvent in its Tracker.lua): guild chat
--
-- Held back during chat messaging lockdown (C_ChatInfo.InChatMessagingLockdown,
-- as Sync.lua) and sent after it.

local _, ns = ...
local L = _G.SoT.L

ns.ANNOUNCE_DEFAULTS = { loot = "RAID", action = "OFFICER", undo = "OFFICER", raid = "GUILD" }
ns.ANNOUNCE_CHANNELS = {
	OFFICER = L("Officer chat"),
	GUILD = L("Guild chat"),
	RAID = L("Raid chat (party outside a raid)"),
	PARTY = L("Party chat"),
	SELF = L("Only me"),
	NONE = L("Nowhere"),
}

local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
local queue = {}
local ticker

local function locked()
	return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

local function flush()
	if locked() then
		return
	end
	while #queue > 0 do
		local item = table.remove(queue, 1)
		pcall(send, item.text, item.channel)
	end
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
end

function ns.AnnounceChannel(kind)
	local prefs = ns.db.prefs
	return prefs["announce_" .. kind] or ns.ANNOUNCE_DEFAULTS[kind] or "SELF"
end

-- ns.Announce("loot" | "action" | "undo", format, ...)
function ns.Announce(kind, fmt, ...)
	local text = string.format(fmt, ...)
	ns.Print("%s", text)
	local channel = ns.AnnounceChannel(kind)
	if channel == "RAID" and not IsInRaid() then
		channel = IsInGroup() and "PARTY" or nil
	elseif channel == "PARTY" and not IsInGroup() then
		channel = nil
	elseif (channel == "OFFICER" or channel == "GUILD") and not IsInGuild() then
		channel = nil
	elseif channel == "SELF" or channel == "NONE" then
		channel = nil
	end
	if not channel then
		return
	end
	-- Chat takes 255 characters.
	text = "[SoT EPGP] " .. text
	if #text > 255 then
		text = text:sub(1, 252) .. "..."
	end
	queue[#queue + 1] = { text = text, channel = channel }
	flush()
	if #queue > 0 and not ticker then
		ticker = C_Timer.NewTicker(2, flush)
	end
end

-- For SoTRaid's raid events.
function SoTEPGP_Announce(kind, text)
	ns.Announce(kind, "%s", text)
end
