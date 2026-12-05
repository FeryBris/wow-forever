-- The raid being recorded: SoTRaidDB.current.
--
-- A raid starts when you're in a raid group inside a raid instance, and it
-- lasts while you come back within GRACE (wipes, run-backs, a disconnect,
-- a /reload). Leaving for longer, joining another raid instance, or
-- /sotraid end finishes it: Export.lua turns it into the JSON SoT
-- Companion uploads.
--
-- Attendance works like HeadCount's: every member has time segments,
-- "raid" (in the group, online), "offline" (in the group, offline) and
-- "bench" (on the bench list). A tick every TICK seconds (and every roster
-- change) extends the open segment or starts a new one.
--
-- The bench: everyone in a bench group (settings.benchGroups, 7 and 8 by
-- default) goes on raid.bench and stays there after leaving the group;
-- moving into another group takes them off. /sotraid bench add puts
-- someone outside the group on it. SoTEPGP gives the bench its bench % of
-- boss EP.

local _, ns = ...

local TICK = 60
local GRACE = 30 * 60 -- seconds outside the instance before the raid ends
local BOSS_LOOT_WINDOW = 10 * 60 -- loot this soon after a kill came from that boss
local TRASH = "Trash mob" -- HeadCount's source for loot without a boss

local Tracker = {}
ns.Tracker = Tracker

local function now()
	return GetServerTime()
end

-- GetInstanceInfo: name, instanceType, difficultyID, difficultyName,
-- maxPlayers, dynamicDifficulty, isDynamic, instanceID (doc; RCLootCouncil
-- and GuildOS read it the same way on Forever).
local function instanceInfo()
	local name, instanceType, difficultyID, difficultyName, maxPlayers, _, _, instanceID = GetInstanceInfo()
	return {
		name = name,
		type = instanceType,
		difficultyID = difficultyID,
		difficultyName = difficultyName,
		maxPlayers = maxPlayers,
		instanceID = instanceID,
	}
end

-- "40 Player", "20 Player": RaidImport finds the difficulty by its size
-- and the word "heroic".
local function difficultyLabel(info)
	local size = tonumber(info.maxPlayers) or 0
	local label = size > 0 and (size .. " Player") or (info.difficultyName or "")
	if info.difficultyName and info.difficultyName:lower():find("heroic") then
		label = label .. " (Heroic)"
	end
	return label
end

local function insideRaid()
	local info = instanceInfo()
	return IsInRaid() and info.type == "raid", info
end

-- settings.benchGroups = { 7, 8 }
function ns.IsBenchGroup(subgroup)
	for _, group in ipairs(SoTRaidDB.settings.benchGroups or {}) do
		if group == subgroup then
			return true
		end
	end
	return false
end

-- Raid events (started, finished, boss killed): printed here, and announced
-- through SoTEPGP (its Announcements tab, "Raid events", guild chat by
-- default). Every raider records, so only the raid leader announces what
-- happens by itself; what someone does by hand, they announce.
function ns.RaidEvent(byHand, fmt, ...)
	local text = string.format(fmt, ...)
	if SoTEPGP_Announce and (byHand or UnitIsGroupLeader("player")) then
		SoTEPGP_Announce("raid", text)
	else
		ns.Print("%s", text)
	end
end

function Tracker:Current()
	return SoTRaidDB.current
end

-- Every member of the group right now: name -> { class, online, unit }.
function Tracker:GroupMembers()
	local members = {}
	local count = GetNumGroupMembers() or 0
	for i = 1, count do
		local unit = "raid" .. i
		local name = ns.UnitFullName(unit)
		-- GetRaidRosterInfo: name, rank, subgroup, level, class, fileName,
		-- zone, online (doc).
		local rosterName, _, subgroup = GetRaidRosterInfo(i)
		if ns.IsSecret(subgroup) then
			subgroup = nil
		end
		if not name and not ns.IsSecret(rosterName) then
			name = ns.ShortName(rosterName)
		end
		if name then
			name = ns.CanonicalName(name)
			local _, classFile = UnitClass(unit)
			local online = UnitIsConnected(unit)
			if ns.IsSecret(classFile, online) then
				classFile, online = nil, true
			end
			members[name] = {
				subgroup = subgroup,
				class = classFile,
				online = online and true or false,
				level = UnitLevel(unit),
				race = select(2, UnitRace(unit)),
				sex = UnitSex(unit),
				guild = GetGuildInfo(unit),
			}
		end
	end
	return members
end

local function ensurePlayer(raid, name, info)
	local player = raid.players[name]
	if not player then
		player = { segments = {} }
		raid.players[name] = player
	end
	if info then
		for _, key in ipairs({ "class", "level", "race", "sex", "guild" }) do
			local value = info[key]
			if value ~= nil and not ns.IsSecret(value) then
				player[key] = value
			end
		end
	end
	return player
end

-- Extends the open segment when the state is the same, else closes it and
-- opens a new one. state nil = not part of the raid right now.
local function track(player, state, t)
	local segments = player.segments
	local open = segments[#segments]
	if open and not open.closed then
		if open.kind == state then
			open.e = t
			return
		end
		open.e = t
		open.closed = true
	end
	if state then
		segments[#segments + 1] = { kind = state, s = t, e = t }
	end
end

function Tracker:Snapshot()
	local raid = self:Current()
	if not raid then
		return
	end
	local t = now()
	local members = self:GroupMembers()
	for name, info in pairs(members) do
		local player = ensurePlayer(raid, name, info)
		if ns.IsBenchGroup(info.subgroup) then
			raid.bench[name] = true
			track(player, "bench", t)
		else
			if info.subgroup then
				raid.bench[name] = nil -- moved into the raid
			end
			track(player, info.online and "raid" or "offline", t)
		end
	end
	for name in pairs(raid.bench) do
		if not members[name] then
			track(ensurePlayer(raid, name), "bench", t)
		end
	end
	for name, player in pairs(raid.players) do
		if not members[name] and not raid.bench[name] then
			track(player, nil, t)
		end
	end
	raid.lastSeen = t
end

function Tracker:Start(info, manual)
	local t = now()
	ns.Known:Raid(info.name)
	SoTRaidDB.current = {
		id = tostring(t),
		manual = manual or nil,
		zone = info.name,
		instanceID = info.instanceID,
		difficulty = difficultyLabel(info),
		start = t,
		lastSeen = t,
		players = {},
		bench = {},
		bosses = {},
		loot = {},
		awards = {},
	}
	ns.RaidEvent(manual, "recording %s%s.", tostring(info.name), manual and " (started by hand)" or "")
	self:Snapshot()
end

-- Finishes the raid: closes every segment at the last time we saw it and
-- hands it to Export.
function Tracker:Finish(reason)
	local raid = self:Current()
	if not raid then
		return
	end
	raid.finish = raid.lastSeen or now()
	for _, player in pairs(raid.players) do
		local open = player.segments[#player.segments]
		if open and not open.closed then
			open.e = math.min(open.e, raid.finish)
			open.closed = true
		end
	end
	SoTRaidDB.current = nil
	ns.Export:Save(raid)
	ns.RaidEvent(reason == "ended by hand", "%s finished (%s): %d players, %d bosses, %d items.", tostring(raid.zone), reason,
		ns.Count(raid.players), #raid.bosses, #raid.loot)
end

function ns.Count(t)
	local n = 0
	for _ in pairs(t or {}) do
		n = n + 1
	end
	return n
end

-- Called on zone changes, roster changes, login and every tick.
function Tracker:Check()
	local raid = self:Current()
	local inside, info = insideRaid()
	local t = now()

	-- A raid started by hand (/sotraid start, the SoT window) ends only by
	-- hand; it takes the first raid instance it is carried into.
	if raid and raid.manual then
		if inside and not raid.instanceID then
			raid.instanceID, raid.zone, raid.difficulty = info.instanceID, info.name, difficultyLabel(info)
			ns.Known:Raid(raid.zone)
		end
		self:Snapshot()
		return
	end
	if raid and raid.instanceID ~= info.instanceID and inside then
		self:Finish("another raid")
		raid = nil
	end
	if raid and not inside and t - (raid.lastSeen or raid.start) > GRACE then
		self:Finish("left the raid")
		raid = nil
	end
	if inside then
		if not raid then
			self:Start(info)
		else
			self:Snapshot()
		end
	end
end

-- ENCOUNTER_END: encounterID, encounterName, difficultyID, groupSize,
-- success (doc; the combat log carries the same five fields, measured in
-- Forever's WoWCombatLog). The event itself firing for addons is untested.
function Tracker:OnEncounterEnd(encounterID, encounterName, difficultyID, groupSize, success)
	ns.Debug("ENCOUNTER_END", encounterID, encounterName, difficultyID, groupSize, success)
	if success ~= 1 and success ~= true then
		return
	end
	self:Check()
	local raid = self:Current()
	if not raid or ns.IsSecret(encounterID, encounterName) then
		return
	end
	self:AddBoss(encounterID, encounterName)
	ns.RaidEvent(false, "%s killed.", tostring(encounterName))
end

-- A kill, with everyone in the group at that moment.
function Tracker:AddBoss(encounterID, name)
	local raid = self:Current()
	ns.Known:Boss(raid.zone, name)
	local present = {}
	for member in pairs(self:GroupMembers()) do
		present[#present + 1] = member
	end
	table.sort(present)
	raid.bosses[#raid.bosses + 1] = {
		encounterID = encounterID,
		name = name,
		difficulty = raid.difficulty,
		t = now(),
		players = present,
	}
end

-- Starts a raid by hand: the instance we're in, or a name (the zone without
-- one). Ends only by hand.
function Tracker:StartManual(name)
	if self:Current() then
		return false
	end
	local inside, info = insideRaid()
	if not inside then
		-- Outside an instance the size is the group's, rounded up to a raid size.
		local size = 40
		for _, n in ipairs({ 10, 20, 25, 40 }) do
			if (GetNumGroupMembers() or 0) <= n then
				size = n
				break
			end
		end
		info = { name = (name and name ~= "") and name or GetRealZoneText(), maxPlayers = size }
	elseif name and name ~= "" then
		info.name = name
	end
	self:Start(info, true)
	return true
end

-- An item handed out by hand (SoTEPGP's Loot tab): the raid's loot for the
-- website, and an award like RCLootCouncil's.
-- award = { id, link, winner, response, responseId, boss }
function Tracker:AddAward(award)
	local raid = self:Current()
	if not raid then
		return false
	end
	local t = now()
	award.t = t
	award.winner = ns.CanonicalName(award.winner)
	raid.awards = raid.awards or {}
	raid.awards[#raid.awards + 1] = award
	raid.loot[#raid.loot + 1] = {
		awardId = award.id,
		id = ns.ItemIdFromLink(award.link),
		name = ns.ItemNameFromLink(award.link),
		link = award.link,
		quality = ns.ItemQualityFromLink(award.link),
		looter = award.winner,
		source = award.boss or TRASH,
		zone = raid.zone,
		t = t,
	}
	return true
end

-- For SoTEPGP's SoT window.
function SoTRaid_Start(name)
	return Tracker:StartManual(name)
end

function SoTRaid_End()
	if not Tracker:Current() then
		return false
	end
	Tracker:Snapshot()
	Tracker:Finish("ended by hand")
	return true
end

function SoTRaid_AddBoss(name)
	if not Tracker:Current() or not name or name == "" then
		return nil
	end
	Tracker:AddBoss(nil, name)
	return Tracker:Current().difficulty
end

function SoTRaid_AddAward(award)
	return Tracker:AddAward(award)
end

-- Changes an award by hand (SoTEPGP's Loot tab right-click), in the raid
-- being recorded or a stored one. changes = { removed, winner, response,
-- responseId, boss }. Stored raids get their exports rebuilt.
function SoTRaid_UpdateAward(id, changes)
	local list = { SoTRaidDB.current }
	for _, raid in pairs(SoTRaidDB.records) do
		list[#list + 1] = raid
	end
	for _, raid in ipairs(list) do
		for i, award in ipairs(raid.awards or {}) do
			if award.id == id then
				local loot
				for j, item in ipairs(raid.loot) do
					if item.awardId == id then
						loot = j
					end
				end
				if changes.removed then
					table.remove(raid.awards, i)
					if loot then
						table.remove(raid.loot, loot)
					end
				else
					if changes.winner then
						award.winner = ns.CanonicalName(changes.winner)
						if loot then
							raid.loot[loot].looter = award.winner
						end
					end
					if changes.response then
						award.response, award.responseId = changes.response, changes.responseId
					end
					if changes.boss ~= nil then
						award.boss = changes.boss ~= "" and changes.boss or nil
						if loot then
							raid.loot[loot].source = award.boss or TRASH
						end
					end
				end
				SoTRaid_Reexport()
				return true
			end
		end
	end
	return false
end

-- Rebuilds the stored raids' JSON (after RCLootCouncil's history or an
-- award by hand changed). SoT Companion skips raids it already uploaded.
function SoTRaid_Reexport()
	for id, raid in pairs(SoTRaidDB.records) do
		local saved = SoTRaidDB.raids[id]
		if saved then
			saved.raidJson = ns.Export:RaidJson(raid)
			saved.lootJson = ns.Export:LootJson(raid)
		end
	end
end

-- Loot messages ("Blue Black receives loot: [Item]."), parsed with the
-- client's own format strings. Multiple-item variants first: LOOT_ITEM_SELF
-- has no trailing dot, so its pattern would also match "[Item]x2"
-- (measured by GuildArmory, LootTracker.lua).
local patterns
local function lootPatterns()
	if patterns then
		return patterns
	end
	patterns = {}
	local function toPattern(s)
		if type(s) ~= "string" then
			return nil
		end
		s = s:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
		s = s:gsub("%%%%s", "(.-)")
		s = s:gsub("%%%%d", "(%%d+)")
		return "^" .. s .. "$"
	end
	for _, def in ipairs({
		{ "LOOT_ITEM_SELF_MULTIPLE", false },
		{ "LOOT_ITEM_PUSHED_SELF_MULTIPLE", false },
		{ "LOOT_ITEM_MULTIPLE", true },
		{ "LOOT_ITEM_PUSHED_MULTIPLE", true },
		{ "LOOT_ITEM_SELF", false },
		{ "LOOT_ITEM_PUSHED_SELF", false },
		{ "LOOT_ITEM", true },
		{ "LOOT_ITEM_PUSHED", true },
	}) do
		local pattern = toPattern(_G[def[1]])
		if pattern then
			patterns[#patterns + 1] = { pattern = pattern, hasPlayer = def[2] }
		end
	end
	return patterns
end

local function parseLoot(message)
	for _, entry in ipairs(lootPatterns()) do
		local a, b = message:match(entry.pattern)
		if a then
			if entry.hasPlayer then
				return a, b
			end
			return ns.UnitFullName("player"), a
		end
	end
	return nil
end

function Tracker:OnChatLoot(message)
	local raid = self:Current()
	if not raid or type(message) ~= "string" or ns.IsSecret(message) then
		return
	end
	local looter, link = parseLoot(message)
	local itemID = ns.ItemIdFromLink(link)
	if not looter or not itemID then
		return
	end
	local quality = ns.ItemQualityFromLink(link)
	if not quality then
		local _, _, q = C_Item.GetItemInfo(link)
		quality = q
	end
	if (quality or 0) < (SoTRaidDB.settings.minQuality or 4) then
		return
	end

	local t = now()
	local source = TRASH
	local last = raid.bosses[#raid.bosses]
	if last and t - last.t <= BOSS_LOOT_WINDOW then
		source = last.name
	end
	raid.loot[#raid.loot + 1] = {
		id = itemID,
		name = ns.ItemNameFromLink(link),
		link = link,
		quality = quality,
		looter = ns.CanonicalName(looter),
		source = source,
		zone = raid.zone,
		t = t,
	}
end

-- Debug trail of raw event payloads (the first raids are the probe:
-- FOREVER_PLAN.md > Ground rules). /sotraid debug on|off.
function ns.Debug(...)
	if not SoTRaidDB.settings.debug then
		return
	end
	local parts = {}
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		parts[i] = ns.IsSecret(v) and "<secret>" or tostring(v)
	end
	local log = SoTRaidDB.debugLog
	log[#log + 1] = date("%Y-%m-%d %H:%M:%S") .. " " .. table.concat(parts, " | ")
	while #log > 200 do
		table.remove(log, 1)
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("GUILD_ROSTER_UPDATE")
frame:RegisterEvent("ENCOUNTER_END")
frame:RegisterEvent("CHAT_MSG_LOOT")
frame:RegisterEvent("PLAYER_LOGOUT")

frame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		if ... ~= "SoTRaid" then
			return
		end
		SoTRaidDB = SoTRaidDB or {}
		SoTRaidDB.raids = SoTRaidDB.raids or {}
		SoTRaidDB.records = SoTRaidDB.records or {}
		SoTRaidDB.settings = SoTRaidDB.settings or {}
		SoTRaidDB.settings.minQuality = SoTRaidDB.settings.minQuality or 4
		SoTRaidDB.settings.benchGroups = SoTRaidDB.settings.benchGroups or { 7, 8 }
		SoTRaidDB.debugLog = SoTRaidDB.debugLog or {}
		SoTRaidDB.known = SoTRaidDB.known or {}
		ns.Export:Prune()
		ns.Known:Seed()
		C_Timer.NewTicker(TICK, function()
			Tracker:Check()
		end)
	elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" or event == "GROUP_ROSTER_UPDATE" then
		Tracker:Check()
	elseif event == "GUILD_ROSTER_UPDATE" then
		ns.RefreshRosterNames()
	elseif event == "ENCOUNTER_END" then
		Tracker:OnEncounterEnd(...)
	elseif event == "CHAT_MSG_LOOT" then
		Tracker:OnChatLoot(...)
	elseif event == "PLAYER_LOGOUT" then
		-- RCLootCouncil's history can arrive after a raid finished (late
		-- awards, a council member's sync): rebuild the recent loot exports.
		ns.Export:RefreshRecent()
	end
end)

-- Editing a raid by hand (SoTEPGP's Raids tab), the one being recorded or a
-- stored one. Stored raids get their exports rebuilt. Each returns the
-- thing it added, or nil and why.

local function findRaid(id)
	if SoTRaidDB.current and SoTRaidDB.current.id == id then
		return SoTRaidDB.current, true
	end
	return SoTRaidDB.records[id], false
end

local function raidEnd(raid, recording)
	return recording and now() or (raid.finish or raid.lastSeen or raid.start)
end

-- A player for the whole raid (so far): one "raid" segment. While
-- recording, the next tick closes it if they aren't in the group.
function SoTRaid_AddPlayer(id, name, info)
	local raid, recording = findRaid(id)
	name = ns.CanonicalName(name or "")
	if not raid or not name then
		return nil, "no raid or no name"
	end
	if raid.players[name] and #raid.players[name].segments > 0 then
		return nil, name .. " is already in the raid"
	end
	local player = ensurePlayer(raid, name, info)
	player.segments[#player.segments + 1] = {
		kind = "raid", s = raid.start, e = raidEnd(raid, recording), closed = not recording or nil,
	}
	if not recording then
		SoTRaid_Reexport()
	end
	return player
end

-- On / off the bench. A stored raid: on = bench time for the whole raid if
-- they have no time yet; off = their bench time goes (and they, if that
-- was all they had), so the export doesn't count them benched.
function SoTRaid_SetBench(id, name, onBench)
	local raid, recording = findRaid(id)
	name = ns.CanonicalName(name or "")
	if not raid or not name then
		return nil, "no raid or no name"
	end
	if not onBench and not raid.bench[name] then
		return nil, name .. " isn't on the bench"
	end
	raid.bench[name] = onBench or nil
	if not recording then
		local player = ensurePlayer(raid, name)
		if onBench and #player.segments == 0 then
			player.segments[1] = { kind = "bench", s = raid.start, e = raidEnd(raid, false), closed = true }
		elseif not onBench then
			for i = #player.segments, 1, -1 do
				if player.segments[i].kind == "bench" then
					table.remove(player.segments, i)
				end
			end
			if #player.segments == 0 then
				raid.players[name] = nil
			end
		end
		SoTRaid_Reexport()
	end
	return true
end

-- Who was in the raid (a "raid" or "offline" segment) at time t.
local function presentAt(raid, t)
	local present = {}
	for name, player in pairs(raid.players) do
		for _, segment in ipairs(player.segments) do
			if segment.kind ~= "bench" and segment.s <= t and t <= segment.e then
				present[#present + 1] = name
				break
			end
		end
	end
	table.sort(present)
	return present
end

-- A kill at t (nil: now while recording - the group as it is - else the
-- raid's end).
function SoTRaid_AddBossAt(id, name, t)
	local raid, recording = findRaid(id)
	if not raid or not name or name == "" then
		return nil, "no raid or no boss name"
	end
	local boss
	if recording and not t then
		Tracker:AddBoss(nil, name)
		boss = raid.bosses[#raid.bosses]
	else
		t = t or raidEnd(raid, false)
		boss = { name = name, difficulty = raid.difficulty, t = t, players = presentAt(raid, t) }
		raid.bosses[#raid.bosses + 1] = boss
		ns.Known:Boss(raid.zone, name)
		table.sort(raid.bosses, function(a, b)
			return a.t < b.t
		end)
	end
	if not recording then
		SoTRaid_Reexport()
	end
	return boss
end

-- An item that dropped: { link, looter, source, t } (t nil: now / the end).
function SoTRaid_AddLoot(id, item)
	local raid, recording = findRaid(id)
	local itemId = item and ns.ItemIdFromLink(item.link)
	if not raid or not itemId or not item.looter or item.looter == "" then
		return nil, "no raid, item or looter"
	end
	local t = item.t or raidEnd(raid, recording)
	local loot = {
		id = itemId,
		name = ns.ItemNameFromLink(item.link),
		link = item.link,
		quality = ns.ItemQualityFromLink(item.link),
		looter = ns.CanonicalName(item.looter),
		source = (item.source and item.source ~= "") and item.source or TRASH,
		zone = raid.zone,
		t = t,
	}
	raid.loot[#raid.loot + 1] = loot
	table.sort(raid.loot, function(a, b)
		return (a.t or 0) < (b.t or 0)
	end)
	if not recording then
		SoTRaid_Reexport()
	end
	return loot
end

-- Changing or removing what a raid has (the Raids tab's right-click menus).
-- entry is the table from raid.bosses / raid.loot itself.

local function changed(raid, recording)
	if not recording then
		SoTRaid_Reexport()
	end
	return true
end

-- Out of the raid (and off its bench). While recording, someone still in
-- the group comes back with the next tick.
function SoTRaid_RemovePlayer(id, name)
	local raid, recording = findRaid(id)
	if not raid or not name or not raid.players[name] then
		return nil, "not in the raid"
	end
	raid.players[name] = nil
	raid.bench[name] = nil
	return changed(raid, recording)
end

-- Their time as one "raid" segment from s to e (e nil while recording: still
-- open, the ticks carry it on).
function SoTRaid_SetPlayerTimes(id, name, s, e)
	local raid, recording = findRaid(id)
	local player = raid and name and raid.players[name]
	if not player or not s then
		return nil, "not in the raid, or no time"
	end
	e = e or raidEnd(raid, recording)
	if e < s then
		return nil, "it ends before it starts"
	end
	local open = recording and e >= now() - 120
	player.segments = { { kind = "raid", s = s, e = e, closed = not open or nil } }
	return changed(raid, recording)
end

-- changes = { removed, name, t } (a new time: the players are who was in the
-- raid then).
function SoTRaid_EditBoss(id, boss, changes)
	local raid, recording = findRaid(id)
	if not raid then
		return nil, "no raid"
	end
	for i, entry in ipairs(raid.bosses) do
		if entry == boss then
			if changes.removed then
				table.remove(raid.bosses, i)
			else
				if changes.name and changes.name ~= "" then
					boss.name = changes.name
					ns.Known:Boss(raid.zone, changes.name)
				end
				if changes.t then
					boss.t = changes.t
					boss.players = presentAt(raid, changes.t)
					table.sort(raid.bosses, function(a, b)
						return a.t < b.t
					end)
				end
			end
			return changed(raid, recording)
		end
	end
	return nil, "no such kill"
end

-- changes = { removed, looter, source, t }
function SoTRaid_EditLoot(id, item, changes)
	local raid, recording = findRaid(id)
	if not raid then
		return nil, "no raid"
	end
	for i, entry in ipairs(raid.loot) do
		if entry == item then
			if changes.removed then
				table.remove(raid.loot, i)
			else
				if changes.looter then
					local looter = ns.CanonicalName(changes.looter)
					if not looter then
						return nil, "no looter"
					end
					item.looter = looter
				end
				if changes.source then
					item.source = changes.source ~= "" and changes.source or TRASH
				end
				if changes.t then
					item.t = changes.t
					table.sort(raid.loot, function(a, b)
						return (a.t or 0) < (b.t or 0)
					end)
				end
			end
			return changed(raid, recording)
		end
	end
	return nil, "no such item"
end

-- changes = { zone, removed } - a stored raid only can be removed (End raid
-- first); removing drops its export too, so SoT Companion won't offer it.
function SoTRaid_EditRaid(id, changes)
	local raid, recording = findRaid(id)
	if not raid then
		return nil, "no raid"
	end
	if changes.removed then
		if recording then
			return nil, "end it first"
		end
		SoTRaidDB.records[id] = nil
		SoTRaidDB.raids[id] = nil
		return true
	end
	if changes.zone and changes.zone ~= "" then
		raid.zone = changes.zone
		for _, item in ipairs(raid.loot) do
			item.zone = changes.zone
		end
		ns.Known:Raid(changes.zone)
	end
	return changed(raid, recording)
end
