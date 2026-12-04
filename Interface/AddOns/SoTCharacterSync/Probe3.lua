-- SoTCharacterSync probe 3: what C_QuestLog.RequestLoadQuestByID gives us
-- for completed quests (web docs/TODO.md: "Character page: all completed
-- quests"). Probe 2 measured that GetTitleForQuestID is nil for almost every
-- completed quest because the client hasn't cached it.
--
--   /sotchar probe3, wait for "done" (about a minute), then /reload.
--
-- Part 1, detail: a sample of completed quests (half vanilla IDs, half
-- Forever-only IDs >= 90000). Each is requested once; we record whether
-- QUEST_DATA_LOAD_RESULT came, how long it took, and every quest-by-ID
-- function before and after.
-- Part 2, coverage: every other completed quest is requested at RATE per
-- second, and we count how many titles become readable.
--
-- Saved to SoTCharacterSyncDB.probe3["First Last"].
--
-- APIs, checked against the Forever export:
--   doc:    C_QuestLog.RequestLoadQuestByID, event QUEST_DATA_LOAD_RESULT
--           (questID, success), C_QuestLog.GetAllCompletedQuestIDs,
--           GetTitleForQuestID, GetQuestDifficultyLevel, GetQuestTagInfo,
--           GetQuestType, GetSuggestedGroupSize, GetQuestObjectives,
--           GetRequiredMoney, GetTimeAllowed, IsRepeatableQuest,
--           IsAccountQuest, IsEliteQuest, IsQuestTrivial,
--           C_QuestLine.GetQuestLineInfo, C_TaskQuest.GetQuestZoneID,
--           C_QuestInfoSystem.GetQuestClassification
--   exists: GetQuestExpansion, GetQuestFactionGroup, GetQuestUiMapID,
--           GetQuestLink (signatures from Ketho's retail annotations)

local _, ns = ...
local Capture, First = ns.Capture, ns.First

local SAMPLE_PER_GROUP = 20
local FOREVER_ID_FROM = 90000
local DETAIL_WAIT = 8 -- seconds after the last detail request
local RATE = 20 -- coverage requests per second
local COVERAGE_WAIT = 8 -- seconds after the last coverage request

local probe
local running = false

local function Title(id)
	local ok, title = pcall(C_QuestLog.GetTitleForQuestID, id)
	if ok and not ns.IsSecret(title) and type(title) == "string" and title ~= "" then
		return title
	end
	return nil
end

-- Everything the client offers for one quest ID.
local function Details(id)
	return {
		title = Capture("C_QuestLog.GetTitleForQuestID", id),
		difficultyLevel = Capture("C_QuestLog.GetQuestDifficultyLevel", id),
		tagInfo = Capture("C_QuestLog.GetQuestTagInfo", id),
		questType = Capture("C_QuestLog.GetQuestType", id),
		groupSize = Capture("C_QuestLog.GetSuggestedGroupSize", id),
		objectives = Capture("C_QuestLog.GetQuestObjectives", id),
		requiredMoney = Capture("C_QuestLog.GetRequiredMoney", id),
		timeAllowed = Capture("C_QuestLog.GetTimeAllowed", id),
		repeatable = Capture("C_QuestLog.IsRepeatableQuest", id),
		accountQuest = Capture("C_QuestLog.IsAccountQuest", id),
		elite = Capture("C_QuestLog.IsEliteQuest", id),
		trivial = Capture("C_QuestLog.IsQuestTrivial", id),
		questLine = Capture("C_QuestLine.GetQuestLineInfo", id),
		taskZone = Capture("C_TaskQuest.GetQuestZoneID", id),
		classification = Capture("C_QuestInfoSystem.GetQuestClassification", id),
		expansion = Capture("GetQuestExpansion", id),
		factionGroup = Capture("GetQuestFactionGroup", id),
		uiMapId = Capture("GetQuestUiMapID", id),
		link = Capture("GetQuestLink", id),
	}
end

-- Picks up to SAMPLE_PER_GROUP vanilla and Forever-only IDs, preferring
-- ones whose title isn't cached yet (those are what we need to load).
local function PickSample(ids)
	local vanilla, forever = {}, {}
	for _, id in ipairs(ids) do
		if not Title(id) then
			local group = id >= FOREVER_ID_FROM and forever or vanilla
			if #group < SAMPLE_PER_GROUP then
				group[#group + 1] = id
			end
		end
	end
	local sample = {}
	for _, id in ipairs(vanilla) do sample[#sample + 1] = id end
	for _, id in ipairs(forever) do sample[#sample + 1] = id end
	return sample
end

-- Requests ids one by one at RATE per second, then calls done.
local function RequestAll(ids, onEach, done)
	local i = 0
	local function nextBatch()
		for _ = 1, RATE do
			i = i + 1
			local id = ids[i]
			if not id then
				return done()
			end
			onEach(id)
		end
		C_Timer.After(1, nextBatch)
	end
	nextBatch()
end

local function Finish()
	probe.meta.finishedAt = time()
	SoTCharacterSyncDB = SoTCharacterSyncDB or {}
	SoTCharacterSyncDB.probe3 = SoTCharacterSyncDB.probe3 or {}
	SoTCharacterSyncDB.probe3[probe.meta.character] = probe
	running = false
	local d, c = probe.detail, probe.coverage
	ns.Print(("done. sample: %d requested, %d events (%d success), %d titled after. all: %d quests, %d titled before, %d after."):format(
		#d.quests, d.events, d.successes, d.titledAfter, c.total, c.titledBefore, c.titledAfter))
	ns.Print("now /reload to save.")
end

local function Coverage(ids)
	local c = probe.coverage
	c.total = #ids
	c.titledBefore = 0
	for _, id in ipairs(ids) do
		if Title(id) then c.titledBefore = c.titledBefore + 1 end
	end
	c.startedAt = GetTime()
	ns.Print(("part 2: loading all %d completed quests (%d per second)..."):format(#ids, RATE))
	RequestAll(ids, function(id)
		if not Title(id) then
			pcall(C_QuestLog.RequestLoadQuestByID, id)
			c.requested = c.requested + 1
		end
	end, function()
		C_Timer.After(COVERAGE_WAIT, function()
			c.seconds = GetTime() - c.startedAt
			c.titledAfter = 0
			for _, id in ipairs(ids) do
				local title = Title(id)
				if title then
					c.titledAfter = c.titledAfter + 1
					c.titles[tostring(id)] = title
				else
					c.stillMissing[#c.stillMissing + 1] = id
				end
			end
			Finish()
		end)
	end)
end

local function Detail(ids)
	local d = probe.detail
	local sample = PickSample(ids)
	local byId = {}
	for _, id in ipairs(sample) do
		local q = { id = id, before = Details(id) }
		byId[id] = q
		d.quests[#d.quests + 1] = q
	end

	local handler = function(_, questID, success)
		d.events = d.events + 1
		if success == true then d.successes = d.successes + 1 end
		local q = byId[questID]
		if q then
			q.loaded = { success = ns.Plain(success), after = GetTime() - (q.requestedAt or GetTime()) }
		elseif #d.otherEvents < 20 then
			d.otherEvents[#d.otherEvents + 1] = { questID = ns.Plain(questID), success = ns.Plain(success) }
		end
	end
	ns.On("QUEST_DATA_LOAD_RESULT", handler)

	ns.Print(("part 1: loading %d sample quests..."):format(#sample))
	RequestAll(sample, function(id)
		byId[id].requestedAt = GetTime()
		byId[id].request = Capture("C_QuestLog.RequestLoadQuestByID", id)
	end, function()
		C_Timer.After(DETAIL_WAIT, function()
			ns.Off("QUEST_DATA_LOAD_RESULT", handler)
			for _, q in ipairs(d.quests) do
				q.after = Details(q.id)
				q.requestedAt = nil
				if Title(q.id) then d.titledAfter = d.titledAfter + 1 end
			end
			Coverage(ids)
		end)
	end)
end

ns.commands.probe3 = function()
	if running then
		ns.Print("probe 3 is already running")
		return
	end
	local first, last = UnitName("player")
	local key = (last and last ~= "") and (first .. " " .. last) or first
	local version, build = GetBuildInfo()
	probe = {
		meta = { addonVersion = ns.VERSION, startedAt = time(), character = key, build = version .. "." .. build },
		detail = { quests = {}, events = 0, successes = 0, titledAfter = 0, otherEvents = {} },
		coverage = { requested = 0, titles = {}, stillMissing = {} },
	}
	local ids = First(Capture("C_QuestLog.GetAllCompletedQuestIDs"))
	if type(ids) ~= "table" or #ids == 0 then
		ns.Print("this character has no completed quests; run it on one that has")
		return
	end
	running = true
	ns.Print(("probe 3: %d completed quests. About a minute, keep playing normally."):format(#ids))
	local ok, err = pcall(Detail, ids)
	if not ok then
		running = false
		ns.Print("probe 3 failed: " .. tostring(err))
	end
end
