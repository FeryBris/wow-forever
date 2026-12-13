-- The raid being recorded: SoTDB.raid.current.
--
-- A raid starts when you're in a raid group inside a raid instance, and it
-- lasts while you come back within GRACE (wipes, run-backs, a disconnect,
-- a /reload). Leaving for longer, joining another raid instance, or
-- /sotraid end finishes it: Export.lua turns it into the JSON SoT
-- Companion uploads.
--
-- A dungeon run is recorded the same way (raid.kind = "dungeon"): inside a
-- 5-player instance, with or without a group. The website lists dungeon
-- runs apart from raids; SoTEPGP gives no EP for them (it only awards in a
-- raid instance). One run is one group in one wing (owner, 2026-12-13: a
-- whole afternoon in Dire Maul was one run): a boss of another wing
-- (Wings.lua) ends the run at its last pull, a new group with none of the
-- old members ends it when the old group was last seen, and a run without
-- a single pull isn't saved.
--
-- Every pull is kept (raid.pulls): ENCOUNTER_START to ENCOUNTER_END, a kill
-- or a wipe, with who was in the group. SoT Companion matches them to the
-- combat log's own ENCOUNTER_START / ENCOUNTER_END lines.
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

local _, SoT = ...
local ns = SoT.raid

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

-- "raid" in a raid group inside a raid instance, "dungeon" inside a
-- 5-player instance (any group, or none), else nil.
local function instanceKind(info)
	if info.type == "raid" and IsInRaid() then
		return "raid"
	end
	if info.type == "party" then
		return "dungeon"
	end
	return nil
end

local function insideRaid()
	local info = instanceInfo()
	local kind = instanceKind(info)
	info.kind = kind
	return kind ~= nil, info
end

-- settings.benchGroups = { 7, 8 }
function ns.IsBenchGroup(subgroup)
	for _, group in ipairs(SoTDB.raid.settings.benchGroups or {}) do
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

-- The same for one recording: a dungeon run's events are only printed,
-- never announced to the guild.
local function runEvent(raid, byHand, fmt, ...)
	if raid and raid.kind == "dungeon" then
		ns.Print(fmt, ...)
	else
		ns.RaidEvent(byHand, fmt, ...)
	end
end

function Tracker:Current()
	return SoTDB.raid.current
end

-- The group's unit ids: raid1..40 in a raid, else player and party1..4
-- (a dungeon group, or playing alone).
local function groupUnits()
	local units = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() or 0 do
			units[#units + 1] = { unit = "raid" .. i, index = i }
		end
	else
		units[1] = { unit = "player" }
		for i = 1, GetNumSubgroupMembers() or 0 do
			units[#units + 1] = { unit = "party" .. i }
		end
	end
	return units
end

-- Every member of the group right now: name -> { class, online, unit }.
function Tracker:GroupMembers()
	local members = {}
	for _, entry in ipairs(groupUnits()) do
		local unit = entry.unit
		local name = ns.UnitFullName(unit)
		-- GetRaidRosterInfo: name, rank, subgroup, level, class, fileName,
		-- zone, online (doc). Only in a raid.
		local rosterName, subgroup
		if entry.index then
			rosterName, _, subgroup = GetRaidRosterInfo(entry.index)
		end
		if ns.IsSecret(subgroup) then
			subgroup = nil
		end
		if not name and rosterName and not ns.IsSecret(rosterName) then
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
	-- A dungeon run's group besides you: the last one seen, and when.
	if raid.kind == "dungeon" then
		local crew = Tracker:Others(members)
		if crew then
			raid.crew, raid.crewSeen = crew, t
		end
	end
end

-- The group's other members (name -> true), nil when you're alone.
function Tracker:Others(members)
	local me = ns.UnitFullName("player")
	me = me and ns.CanonicalName(me)
	local others, any = {}, false
	for name in pairs(members or self:GroupMembers()) do
		if name ~= me then
			others[name], any = true, true
		end
	end
	return any and others or nil
end

-- A new group: others with you, none of whom were in the run's last group.
local function newGroup(raid)
	if raid.kind ~= "dungeon" or raid.manual or not raid.crew then
		return false
	end
	local others = Tracker:Others()
	if not others then
		return false
	end
	for name in pairs(others) do
		if raid.crew[name] then
			return false
		end
	end
	return true
end

-- When the run's last pull ended (or began, if still open).
local function lastPullTime(raid)
	local last
	for _, pull in ipairs(raid.pulls or {}) do
		local t = pull.e or pull.s
		if t and (not last or t > last) then
			last = t
		end
	end
	return last
end

function Tracker:Start(info, manual)
	local t = now()
	local kind = info.kind or "raid"
	if kind == "raid" then
		ns.Known:Raid(info.name)
	end
	SoTDB.raid.current = {
		id = tostring(t),
		kind = kind,
		manual = manual or nil,
		zone = info.name,
		instanceID = info.instanceID,
		difficulty = difficultyLabel(info),
		start = t,
		lastSeen = t,
		players = {},
		bench = {},
		bosses = {},
		pulls = {},
		loot = {},
		awards = {},
	}
	runEvent(SoTDB.raid.current, manual, "recording %s%s%s.", tostring(info.name), kind == "dungeon" and " (dungeon)" or "",
		manual and " (started by hand)" or "")
	self:Snapshot()
end

-- Finishes the raid: closes every segment at the last time we saw it and
-- hands it to Export.
function Tracker:Finish(reason, at)
	local raid = self:Current()
	if not raid then
		return
	end
	raid.finish = math.min(at or raid.lastSeen or now(), raid.lastSeen or now())
	if raid.finish < raid.start then
		raid.finish = raid.start
	end
	-- Every segment ends by the finish; whoever only came after it (the next
	-- group, when a dungeon run is split) isn't part of this run.
	for name, player in pairs(raid.players) do
		local kept = {}
		for _, segment in ipairs(player.segments) do
			if segment.s <= raid.finish then
				segment.e = math.min(segment.e, raid.finish)
				segment.closed = true
				kept[#kept + 1] = segment
			end
		end
		player.segments = kept
		if #kept == 0 then
			raid.players[name] = nil
			raid.bench[name] = nil
		end
	end
	SoTDB.raid.current = nil
	if raid.kind == "dungeon" and #(raid.pulls or {}) == 0 then
		ns.Print("%s: no boss pulled, the run isn't saved.", tostring(raid.zone))
		return
	end
	ns.Export:Save(raid)
	local wipes = 0
	for _, pull in ipairs(raid.pulls or {}) do
		if pull.success == false then
			wipes = wipes + 1
		end
	end
	runEvent(raid, reason == "ended by hand", "%s finished (%s): %d players, %d bosses, %d wipes, %d items.", tostring(raid.zone),
		reason, ns.Count(raid.players), #raid.bosses, wipes, #raid.loot)
end

function ns.Count(t)
	local n = 0
	for _ in pairs(t or {}) do
		n = n + 1
	end
	return n
end

-- Combat logging on inside a raid or dungeon, so SoT Companion can record
-- the fights from WoWCombatLog (ENCOUNTER_START / ENCOUNTER_END). Advanced
-- logging too: the Companion and the website read that format. Never turned
-- off here - another addon or /combatlog may want it on (Companion only
-- records while the log says it's inside an instance).
-- LoggingCombat / SetCVar: doc, used the same way by EllesmereUIQoL's
-- AutoLogging on Forever.
local function ensureCombatLogging()
	if SoTDB.raid.settings.autoLog == false then
		return
	end
	if GetCVar and GetCVar("advancedCombatLogging") ~= "1" and SetCVar then
		SetCVar("advancedCombatLogging", 1)
	end
	if LoggingCombat and not LoggingCombat() then
		LoggingCombat(true)
		ns.Print("combat log on (for SoT Companion).")
	end
end

-- Called on zone changes, roster changes, login and every tick.
function Tracker:Check()
	local raid = self:Current()
	local inside, info = insideRaid()
	local t = now()
	if inside then
		ensureCombatLogging()
	end

	-- A raid started by hand (/sotraid start, the SoT window) ends only by
	-- hand; it takes the first raid instance it is carried into.
	if raid and raid.manual then
		if inside and not raid.instanceID then
			raid.instanceID, raid.zone, raid.difficulty = info.instanceID, info.name, difficultyLabel(info)
			raid.kind = info.kind or raid.kind
			if raid.kind ~= "dungeon" then
				ns.Known:Raid(raid.zone)
			end
		end
		self:Snapshot()
		return
	end
	if raid and raid.instanceID ~= info.instanceID and inside then
		self:Finish("another raid")
		raid = nil
	end
	if raid and inside and newGroup(raid) then
		self:Finish("a new group", raid.crewSeen)
		raid = nil
	end
	if raid and not inside and t - (raid.lastSeen or raid.start) > GRACE then
		self:Finish(raid.kind == "dungeon" and "left the dungeon" or "left the raid")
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

local function groupNames()
	local names = {}
	for member in pairs(Tracker:GroupMembers()) do
		names[#names + 1] = member
	end
	table.sort(names)
	return names
end

-- ENCOUNTER_START: encounterID, encounterName, difficultyID, groupSize (doc;
-- Forever's combat log writes the same fields plus the instance id,
-- measured). Opens a pull; two bosses can be pulled together (Zul'Farrak's
-- Nekrum and Sezz'ziz), so open pulls are found by encounter id.
function Tracker:OnEncounterStart(encounterID, encounterName, difficultyID, groupSize)
	ns.Debug("ENCOUNTER_START", encounterID, encounterName, difficultyID, groupSize)
	self:Check()
	local raid = self:Current()
	if not raid or ns.IsSecret(encounterID, encounterName) then
		return
	end
	-- A split dungeon (Dire Maul, Stratholme, Blackrock Spire, Scarlet
	-- Monastery): a boss of another wing starts a new run.
	local wing = raid.kind == "dungeon" and ns.Wings[encounterID] or nil
	if wing then
		if raid.wing and raid.wing ~= wing and not raid.manual then
			self:Finish("another wing", lastPullTime(raid))
			local _, info = insideRaid()
			self:Start(info)
			raid = self:Current()
		end
		if not raid.wing then
			raid.wing, raid.zone = wing, wing
		end
	end
	raid.pulls = raid.pulls or {}
	raid.pulls[#raid.pulls + 1] = {
		encounterID = encounterID,
		name = encounterName,
		difficultyID = difficultyID,
		groupSize = groupSize,
		s = now(),
		players = groupNames(),
	}
end

-- The open pull of this encounter (the latest without an end).
local function openPull(raid, encounterID)
	for i = #(raid.pulls or {}), 1, -1 do
		local pull = raid.pulls[i]
		if pull.encounterID == encounterID and not pull.e then
			return pull
		end
	end
	return nil
end

-- ENCOUNTER_END: encounterID, encounterName, difficultyID, groupSize,
-- success (doc; the combat log carries the same fields and the fight's
-- length in ms, measured in Forever's WoWCombatLog). Closes the pull as a
-- kill or a wipe; a kill is also a boss kill.
function Tracker:OnEncounterEnd(encounterID, encounterName, difficultyID, groupSize, success)
	ns.Debug("ENCOUNTER_END", encounterID, encounterName, difficultyID, groupSize, success)
	self:Check()
	local raid = self:Current()
	if not raid or ns.IsSecret(encounterID, encounterName) then
		return
	end
	local killed = success == 1 or success == true
	local t = now()
	local pull = openPull(raid, encounterID)
	if not pull then
		-- The start was missed (a /reload mid-fight): the end alone.
		pull = { encounterID = encounterID, name = encounterName, difficultyID = difficultyID, groupSize = groupSize,
			players = groupNames() }
		raid.pulls = raid.pulls or {}
		raid.pulls[#raid.pulls + 1] = pull
	end
	pull.e = t
	pull.success = killed
	if not killed then
		runEvent(raid, false, "%s: wipe.", tostring(encounterName))
		return
	end
	self:AddBoss(encounterID, encounterName)
	runEvent(raid, false, "%s killed.", tostring(encounterName))
end

-- A kill, with everyone in the group at that moment.
function Tracker:AddBoss(encounterID, name)
	local raid = self:Current()
	if raid.kind ~= "dungeon" then
		ns.Known:Boss(raid.zone, name)
	end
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
	local list = { SoTDB.raid.current }
	for _, raid in pairs(SoTDB.raid.records) do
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
	for id, raid in pairs(SoTDB.raid.records) do
		local saved = SoTDB.raid.raids[id]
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

-- Loot is recorded in raids only (owner, 2026-12-12): a dungeon run keeps
-- its pulls and players, not its drops.
function Tracker:OnChatLoot(message)
	local raid = self:Current()
	if not raid or raid.kind == "dungeon" or type(message) ~= "string" or ns.IsSecret(message) then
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
	if (quality or 0) < (SoTDB.raid.settings.minQuality or 4) then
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
	if not SoTDB.raid.settings.debug then
		return
	end
	local parts = {}
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		parts[i] = ns.IsSecret(v) and "<secret>" or tostring(v)
	end
	local log = SoTDB.raid.debugLog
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
frame:RegisterEvent("ENCOUNTER_START")
frame:RegisterEvent("ENCOUNTER_END")
frame:RegisterEvent("CHAT_MSG_LOOT")
frame:RegisterEvent("PLAYER_LOGOUT")

local function onEvent(event, ...)
	if event == "ADDON_LOADED" then
		if ... ~= "SoT" then
			return
		end
		SoTDB.raid = SoTDB.raid or {}
		SoTDB.raid.raids = SoTDB.raid.raids or {}
		SoTDB.raid.records = SoTDB.raid.records or {}
		SoTDB.raid.settings = SoTDB.raid.settings or {}
		SoTDB.raid.settings.minQuality = SoTDB.raid.settings.minQuality or 4
		SoTDB.raid.settings.benchGroups = SoTDB.raid.settings.benchGroups or { 7, 8 }
		SoTDB.raid.debugLog = SoTDB.raid.debugLog or {}
		SoTDB.raid.known = SoTDB.raid.known or {}
		ns.Export:Prune()
		ns.Known:Seed()
		C_Timer.NewTicker(TICK, function()
			Tracker:Check()
		end)
	elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" or event == "GROUP_ROSTER_UPDATE" then
		Tracker:Check()
	elseif event == "GUILD_ROSTER_UPDATE" then
		ns.RefreshRosterNames()
	elseif event == "ENCOUNTER_START" then
		Tracker:OnEncounterStart(...)
	elseif event == "ENCOUNTER_END" then
		Tracker:OnEncounterEnd(...)
	elseif event == "CHAT_MSG_LOOT" then
		Tracker:OnChatLoot(...)
	elseif event == "PLAYER_LOGOUT" then
		-- RCLootCouncil's history can arrive after a raid finished (late
		-- awards, a council member's sync): rebuild the recent loot exports.
		ns.Export:RefreshRecent()
	end
end

-- One event's error doesn't stop the recording: it is reported once per
-- session in chat and kept in the debug log (/sotraid debug), and the next
-- events are handled as usual.
local reported = {}
frame:SetScript("OnEvent", function(_, event, ...)
	local ok, err = pcall(onEvent, event, ...)
	if ok then
		return
	end
	err = tostring(err)
	local log = SoTDB and SoTDB.raid and SoTDB.raid.debugLog
	if log then
		log[#log + 1] = date("%Y-%m-%d %H:%M:%S") .. " ERROR " .. event .. " | " .. err
		while #log > 200 do
			table.remove(log, 1)
		end
	end
	if not reported[err] then
		reported[err] = true
		ns.Print("raid tracking hit an error on %s (kept recording): %s", event, err)
	end
end)

-- Editing a raid by hand (SoTEPGP's Raids tab), the one being recorded or a
-- stored one. Stored raids get their exports rebuilt. Each returns the
-- thing it added, or nil and why.

local function findRaid(id)
	if SoTDB.raid.current and SoTDB.raid.current.id == id then
		return SoTDB.raid.current, true
	end
	return SoTDB.raid.records[id], false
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
		SoTDB.raid.records[id] = nil
		SoTDB.raid.raids[id] = nil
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
