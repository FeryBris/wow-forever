-- SoTCharacterSync quests: completed quests per character, and one shared
-- quest list per WoW account (name, level, tag, zone). Design: web
-- docs/TODO.md "Character page: all completed quests"; measured by probe 3
-- (FOREVER_PLAN.md).
--
-- SavedVariables:
--   SoTDB.chars.questCatalog = {
--     build = "1.60.1.71139",
--     quests = { [640] = "The Broken Sigil|30|Elite|The Barrens", ... },
--     misses = { [98289] = 2, ... },   -- loads that never answered
--     stale = { [640] = true, ... },   -- read under an older game build
--   }
--   SoTDB.chars.questsByCharacter["First Last"] = {
--     completed = { 382, 640, ... },   -- every completed quest ID
--     completedAt = { [640] = 1796402311, ... }, -- only for quests handed in from now on
--     scannedAt = time(),
--   }
--
-- Upload (0.6.0, read by the SoT Companion):
--   - each guild character's entry in SoTDB.chars.json gets
--     quests = { completed = { ids }, completedAt = { ["640"] = time } }
--     (Export.lua Save; characters outside the guild are never exported)
--   - SoTDB.chars.questCatalogJson = the account's quest list as JSON,
--     { "build": "...", "quests": { "640": "name|level|tag|category" } },
--     written at logout / reload. A string of its own: the characters map
--     in .json keeps its shape, or older Companions couldn't read it.
--
-- Cost:
--   - A quest already in the list is never loaded again (per account).
--   - Accepting or handing in a quest: one read, no load (it's in the log).
--   - Old completed quests missing from the list load in the background,
--     LOAD_PER_TICK per second, paused in combat; the timer stops when done.
--   - GetTitleForQuestID is only called on quests that are loaded (it
--     seems to start a load by itself, probe 3).
--   - After a game patch (the build changes) every entry is marked stale
--     and read again, REFRESH_PER_TICK per second, after the missing ones -
--     a renamed or changed quest catches up. A stale entry stays in the
--     list until then (left out of the upload - see PLAYER_LOGOUT); one that never answers keeps its
--     old values. Misses are forgotten too: a hidden quest may load now.
--
-- APIs, checked against the Forever export:
--   doc:      C_QuestLog.GetAllCompletedQuestIDs, RequestLoadQuestByID,
--             GetTitleForQuestID, GetQuestDifficultyLevel, GetQuestTagInfo,
--             GetLogIndexForQuestID, GetHeaderIndexForQuest, GetInfo,
--             GetNumQuestLogEntries; events QUEST_DATA_LOAD_RESULT,
--             QUEST_ACCEPTED, QUEST_TURNED_IN, QUEST_REMOVED; C_Timer
--   measured: completed IDs, load result, title, level, tag (probe 3)
--   untested: zone from the quest log header (GetHeaderIndexForQuest /
--             GetInfo(...).isHeader), reading a quest right after
--             QUEST_ACCEPTED

local _, SoT = ...
local ns = SoT.chars

local START_DELAY = 15 -- seconds after login before the background work
local LOAD_PER_TICK = 5 -- quest loads requested per second
local LOAD_TIMEOUT = 30 -- seconds without an answer = a miss
local MAX_MISSES = 3 -- then the ID is skipped for good (hidden quests)
local REFRESH_PER_TICK = 1 -- stale entries re-read per second after a patch

local queue, queued, pending = {}, {}, {}
local refresh, refreshing = {}, {}
local ticker
local inCombat = false

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function S(v)
	if ns.IsSecret(v) then
		return nil
	end
	return v
end

local function Call(fn, ...)
	local ok, a = pcall(fn, ...)
	if ok then
		return S(a)
	end
	return nil
end

local function CharacterKey()
	local first, last = UnitName("player")
	first, last = S(first), S(last)
	if not first then
		return nil
	end
	return (last and last ~= "") and (first .. " " .. last) or first
end

local function Catalog()
	SoTDB.chars = SoTDB.chars or {}
	local c = SoTDB.chars.questCatalog
	if not c then
		c = { quests = {}, misses = {} }
		SoTDB.chars.questCatalog = c
	end
	c.quests = c.quests or {}
	c.misses = c.misses or {}
	c.stale = c.stale or {}
	return c
end

local function MyQuests()
	local key = CharacterKey()
	if not key then
		return nil
	end
	SoTDB.chars.questsByCharacter = SoTDB.chars.questsByCharacter or {}
	local mine = SoTDB.chars.questsByCharacter[key]
	if not mine then
		mine = { completed = {}, completedAt = {} }
		SoTDB.chars.questsByCharacter[key] = mine
	end
	mine.completedAt = mine.completedAt or {}
	return mine
end

local function Debug(msg)
	if SoTDB.chars and SoTDB.chars.questDebug then
		ns.Print("quests: " .. msg)
	end
end

-- Entries are one string "name|level|tag|zone" (one string, not a table,
-- per quest keeps memory low). "|" can't appear inside a field.
local function Clean(s)
	if type(s) ~= "string" then
		return ""
	end
	return (s:gsub("|", "/"))
end

local function Parse(entry)
	if type(entry) ~= "string" then
		return nil
	end
	local name, level, tag, zone = entry:match("^(.-)|(.-)|(.-)|(.*)$")
	return name, level, tag, zone
end
ns.ParseQuestEntry = Parse

---------------------------------------------------------------------------
-- Reading one quest (only call it when the quest is loaded)
---------------------------------------------------------------------------

-- The quest log header above this quest (a zone in a vanilla-style log),
-- or nil when the quest isn't in the log.
local function ZoneFromLog(questID)
	local headerIndex = Call(C_QuestLog.GetHeaderIndexForQuest, questID)
	if type(headerIndex) == "number" then
		local info = Call(C_QuestLog.GetInfo, headerIndex)
		if type(info) == "table" and info.isHeader and type(info.title) == "string" then
			return info.title
		end
	end
	-- Fallback: walk up from the quest's own row to the nearest header.
	local index = Call(C_QuestLog.GetLogIndexForQuestID, questID)
	if type(index) ~= "number" then
		return nil
	end
	for i = index - 1, 1, -1 do
		local info = Call(C_QuestLog.GetInfo, i)
		if type(info) == "table" and info.isHeader then
			return type(info.title) == "string" and info.title or nil
		end
	end
	return nil
end

-- Writes or improves the list entry. Returns the entry, or nil when the
-- quest has no name yet. An existing entry keeps its zone unless we now
-- have one and it didn't.
local function Record(questID, zone)
	local catalog = Catalog()
	local title = Call(C_QuestLog.GetTitleForQuestID, questID)
	if type(title) ~= "string" or title == "" then
		return nil
	end
	local level = Call(C_QuestLog.GetQuestDifficultyLevel, questID)
	local tagInfo = Call(C_QuestLog.GetQuestTagInfo, questID)
	local tag = type(tagInfo) == "table" and S(tagInfo.tagName) or nil

	local _, _, _, oldZone = Parse(catalog.quests[questID])
	if (not zone or zone == "") and oldZone and oldZone ~= "" then
		zone = oldZone
	end
	local entry = table.concat({
		Clean(title),
		type(level) == "number" and level > 0 and tostring(level) or "",
		Clean(tag),
		Clean(zone),
	}, "|")
	catalog.quests[questID] = entry
	catalog.misses[questID] = nil
	catalog.stale[questID] = nil
	return entry
end

---------------------------------------------------------------------------
-- Background loading of old completed quests
---------------------------------------------------------------------------
local function StopTicker()
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
end

local function Miss(questID)
	local catalog = Catalog()
	catalog.misses[questID] = (catalog.misses[questID] or 0) + 1
	-- A stale entry that keeps not answering keeps its old values.
	if catalog.misses[questID] >= MAX_MISSES then
		catalog.stale[questID] = nil
	end
end

local function Tick()
	local now = GetTime()
	for questID, at in pairs(pending) do
		if now - at > LOAD_TIMEOUT then
			pending[questID] = nil
			Miss(questID)
		end
	end
	if inCombat then
		return
	end
	local catalog = Catalog()
	local sent = 0
	while sent < LOAD_PER_TICK and #queue > 0 do
		local questID = table.remove(queue)
		queued[questID] = nil
		if not catalog.quests[questID] and not pending[questID] then
			pending[questID] = now
			pcall(C_QuestLog.RequestLoadQuestByID, questID)
			sent = sent + 1
		end
	end
	-- Missing quests first; then, slower, the entries a patch made stale.
	if #queue == 0 then
		sent = 0
		while sent < REFRESH_PER_TICK and #refresh > 0 do
			local questID = table.remove(refresh)
			refreshing[questID] = nil
			if catalog.stale[questID] and not pending[questID] then
				pending[questID] = now
				pcall(C_QuestLog.RequestLoadQuestByID, questID)
				sent = sent + 1
			end
		end
	end
	if #queue == 0 and #refresh == 0 and next(pending) == nil then
		StopTicker()
		Debug("background loading done, " .. ns.CountQuestCatalog() .. " quests in the list")
	end
end

local function Enqueue(questID)
	local catalog = Catalog()
	if catalog.quests[questID] or queued[questID] or pending[questID] then
		return
	end
	if (catalog.misses[questID] or 0) >= MAX_MISSES then
		return
	end
	queued[questID] = true
	queue[#queue + 1] = questID
	if not ticker then
		ticker = C_Timer.NewTicker(1, Tick)
	end
end

local function EnqueueRefresh(questID)
	if refreshing[questID] or pending[questID] then
		return
	end
	refreshing[questID] = true
	refresh[#refresh + 1] = questID
	if not ticker then
		ticker = C_Timer.NewTicker(1, Tick)
	end
end

-- A new game build: every entry is read again (slowly), and quests that
-- never answered get another chance.
local function MarkStale(catalog, newBuild)
	if not catalog.build or catalog.build == newBuild then
		return 0
	end
	local n = 0
	for questID in pairs(catalog.quests) do
		catalog.stale[questID] = true
		n = n + 1
	end
	catalog.misses = {}
	Debug(("game build %s -> %s: %d quests to read again"):format(catalog.build, newBuild, n))
	return n
end

ns.On("QUEST_DATA_LOAD_RESULT", function(_, questID, success)
	questID = S(questID)
	if type(questID) ~= "number" or not pending[questID] then
		return
	end
	pending[questID] = nil
	if S(success) == true and Record(questID) then
		return
	end
	Miss(questID)
end)

---------------------------------------------------------------------------
-- Login: completed list for this character, zones for quests in the log,
-- then queue whatever the shared list is still missing.
---------------------------------------------------------------------------
local function ScanLog()
	local count = Call(C_QuestLog.GetNumQuestLogEntries)
	if type(count) ~= "number" then
		return 0
	end
	local zone, recorded = nil, 0
	for i = 1, count do
		local info = Call(C_QuestLog.GetInfo, i)
		if type(info) == "table" then
			if info.isHeader then
				zone = S(info.title)
			elseif type(S(info.questID)) == "number" and info.questID > 0 and not info.isHidden then
				if Record(info.questID, zone) then
					recorded = recorded + 1
				end
			end
		end
	end
	return recorded
end

local function Start()
	local catalog = Catalog()
	local version, build = GetBuildInfo()
	local newBuild = version .. "." .. build
	MarkStale(catalog, newBuild)
	catalog.build = newBuild

	local inLog = ScanLog()
	local mine = MyQuests()
	local ids = Call(C_QuestLog.GetAllCompletedQuestIDs)
	if not mine or type(ids) ~= "table" then
		return
	end
	mine.completed = ids
	mine.scannedAt = time()
	for _, questID in ipairs(ids) do
		Enqueue(questID)
	end
	for questID in pairs(catalog.stale) do
		EnqueueRefresh(questID)
	end
	-- The character's export now has its completed quests.
	if ns.ScheduleSave then
		ns.ScheduleSave("QUESTS_SCANNED")
	end
	Debug(("%d completed, %d from the quest log, %d to load in the background, %d to read again"):format(
		#ids, inLog, #queue, #refresh))
end

ns.On("PLAYER_ENTERING_WORLD", function(_, isInitialLogin, isReloadingUi)
	if isInitialLogin or isReloadingUi then
		C_Timer.After(START_DELAY, function()
			local ok, err = pcall(Start)
			if not ok then
				ns.Print("quest scan failed: " .. tostring(err))
			end
		end)
	end
end)

ns.On("PLAYER_REGEN_DISABLED", function()
	inCombat = true
end)
ns.On("PLAYER_REGEN_ENABLED", function()
	inCombat = false
end)

---------------------------------------------------------------------------
-- Quest log events: read the quest while it's in the log (free, no load).
---------------------------------------------------------------------------

-- The log may not list the quest at the moment QUEST_ACCEPTED fires, so
-- read it a moment later, and once more if the zone wasn't there yet.
local function RecordAccepted(questID, retry)
	local zone = ZoneFromLog(questID)
	local entry = Record(questID, zone)
	if (not entry or not zone) and not retry then
		C_Timer.After(2, function()
			RecordAccepted(questID, true)
		end)
		return
	end
	Debug(("accepted %d: %s"):format(questID, tostring(entry)))
end

ns.On("QUEST_ACCEPTED", function(_, questID)
	questID = S(questID)
	if type(questID) == "number" then
		C_Timer.After(0.5, function()
			RecordAccepted(questID, false)
		end)
	end
end)

ns.On("QUEST_TURNED_IN", function(_, questID)
	questID = S(questID)
	if type(questID) ~= "number" then
		return
	end
	local mine = MyQuests()
	if mine then
		local known = false
		for _, id in ipairs(mine.completed) do
			if id == questID then
				known = true
				break
			end
		end
		if not known then
			mine.completed[#mine.completed + 1] = questID
		end
		mine.completedAt[questID] = time()
	end
	-- Usually already in the list from QUEST_ACCEPTED; this fills the gap
	-- for quests accepted before this addon version.
	local entry = Record(questID, ZoneFromLog(questID))
	Debug(("handed in %d: %s"):format(questID, tostring(entry)))
	if ns.ScheduleSave then
		ns.ScheduleSave("QUEST_TURNED_IN")
	end
end)

---------------------------------------------------------------------------
-- Upload
---------------------------------------------------------------------------

-- The character's quests for its export entry, or nil before the first scan.
-- Keys of completedAt become strings: the JSON encoder would write a table
-- keyed 1..n as an array.
function ns.QuestsForExport(name)
	local all = SoTDB.chars and SoTDB.chars.questsByCharacter
	local mine = all and name and all[name]
	if not mine or type(mine.completed) ~= "table" or #mine.completed == 0 then
		return nil
	end
	local completedAt = {}
	for questID, at in pairs(mine.completedAt or {}) do
		completedAt[tostring(questID)] = at
	end
	return { completed = mine.completed, completedAt = completedAt }
end

-- SavedVariables reach the disk only at logout / reload, so the catalog's
-- JSON (tens of KB) is built once then, not on every character save.
ns.On("PLAYER_LOGOUT", function()
	local catalog = SoTDB.chars and SoTDB.chars.questCatalog
	if not catalog or not next(catalog.quests or {}) then
		return
	end
	-- Stale entries stay out: the upload says the new build, and the
	-- website lets a newer build win, so old values must not claim it.
	local quests = {}
	for questID, entry in pairs(catalog.quests) do
		if not (catalog.stale and catalog.stale[questID]) then
			quests[tostring(questID)] = entry
		end
	end
	local ok, json = pcall(ns.EncodeJSON, { build = catalog.build, quests = quests })
	if ok then
		SoTDB.chars.questCatalogJson = json
	end
end)

ns.On("QUEST_REMOVED", function(_, questID)
	-- Abandoned (or handed in, which QUEST_TURNED_IN covers): nothing to store.
	Debug(("removed from the log: %s"):format(tostring(S(questID))))
end)

---------------------------------------------------------------------------
-- Commands: /sotchar quests [debug], /sotchar quest <id>
---------------------------------------------------------------------------
function ns.CountQuestCatalog()
	local n = 0
	for _ in pairs(Catalog().quests) do
		n = n + 1
	end
	return n
end

ns.commands.quests = function(msg)
	if string.match(msg or "", "debug") then
		SoTDB.chars.questDebug = not SoTDB.chars.questDebug
		ns.Print("quest messages " .. (SoTDB.chars.questDebug and "on" or "off"))
		return
	end
	local catalog = Catalog()
	local total, withZone, gaveUp, stale = 0, 0, 0, 0
	for _ in pairs(catalog.stale) do
		stale = stale + 1
	end
	for _, entry in pairs(catalog.quests) do
		total = total + 1
		local _, _, _, zone = Parse(entry)
		if zone and zone ~= "" then
			withZone = withZone + 1
		end
	end
	for _, n in pairs(catalog.misses) do
		if n >= MAX_MISSES then
			gaveUp = gaveUp + 1
		end
	end
	local pendingCount = 0
	for _ in pairs(pending) do
		pendingCount = pendingCount + 1
	end
	local mine = MyQuests()
	ns.Print(("quest list: %d quests, %d with a zone, %d skipped (no answer), %d to read again (new game build). Loading: %d queued, %d waiting."):format(
		total, withZone, gaveUp, stale, #queue, pendingCount))
	if mine then
		local dated = 0
		for _ in pairs(mine.completedAt) do
			dated = dated + 1
		end
		ns.Print(("this character: %d completed, %d with a date."):format(#mine.completed, dated))
	end
	ns.Print("/sotchar quest <id> shows one quest; /sotchar quests debug toggles messages.")
end

ns.commands.quest = function(msg)
	local questID = tonumber(string.match(msg or "", "(%d+)"))
	if not questID then
		ns.Print("usage: /sotchar quest <id>")
		return
	end
	local name, level, tag, zone = Parse(Catalog().quests[questID])
	if not name then
		ns.Print(("quest %d: not in the list yet"):format(questID))
		return
	end
	ns.Print(("quest %d: %s, level %s, tag %s, zone %s"):format(questID, name,
		level ~= "" and level or "?", tag ~= "" and tag or "-", zone ~= "" and zone or "?"))
end
