-- Ledger sync over the guild addon channel.
--
-- AceComm-3.0 (splits long messages), AceSerializer-3.0 and LibDeflate come
-- with RCLootCouncil, which talks the same way on Forever. Messages:
--   E  new rows                       (officers -> guild)
--   V  a boss EP / item price         (officers -> guild)
--   S  settings                       (officers -> guild)
--   Q  "rows since t?" + a digest of our ledger per month (anyone, at login)
--   R  the answer: rows, values, alts, settings (one officer answers), in
--      parts of CHUNK rows
-- Only an officer's E / V / S / R is accepted; ids keep rows unique.
--
-- Not everything every time: the digest is, per month (UTC), the row count
-- and a sum of the ids' hashes (order doesn't matter). The answerer sends
-- the last day plus only the months whose digest differs from the asker's;
-- an officer who already has everything gets almost nothing, one away for
-- weeks gets just those weeks (before, only the last day - older rows they
-- missed never came). The answer carries the answerer's digest too, and
-- the asker sends back (E) the rows of months where it still differs - rows
-- only the asker had. A new officer (empty ledger) still gets every row.
-- A Q without a digest (an older version) gets rows since t, as before.
-- During chat messaging lockdown (12.0: C_ChatInfo.InChatMessagingLockdown,
-- doc) messages wait in a queue.

local _, ns = ...
local L = _G.SoT.L

local PREFIX = "SoTEPGP"
local QUERY_OVERLAP = 86400 -- ask for a day more than our newest row
local CHUNK = 150 -- rows per R message

-- Our own object with AceComm embedded, so the registration is ours alone.
local comm = LibStub("AceComm-3.0"):Embed({})
local Serializer = LibStub("AceSerializer-3.0")
local Deflate = LibStub("LibDeflate")

local Sync = {}
ns.Sync = Sync

local queue = {}
local answered = {} -- query id -> the officer whose answer we take

-- What the window's status line shows (Sync:StatusText): our last query,
-- the officer whose answer we took and when, rows that came in.
local state = {}
Sync.state = state

local function locked()
	return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

local function encode(message)
	local serialized = Serializer:Serialize(message)
	return Deflate:EncodeForWoWAddonChannel(Deflate:CompressDeflate(serialized))
end

local function decode(text)
	local compressed = Deflate:DecodeForWoWAddonChannel(text)
	local serialized = compressed and Deflate:DecompressDeflate(compressed)
	if not serialized then
		return nil
	end
	local ok, message = Serializer:Deserialize(serialized)
	return ok and message or nil
end

local function flush()
	if locked() or not IsInGuild() then
		return
	end
	while #queue > 0 do
		comm:SendCommMessage(PREFIX, table.remove(queue, 1), "GUILD", nil, "BULK")
	end
end

-- Messages waiting to be sent (chat messaging lockdown, or not in a guild).
function Sync:Waiting()
	return #queue
end

local function ago(t)
	local s = math.max(0, GetServerTime() - t)
	if s < 60 then
		return L("just now")
	elseif s < 3600 then
		return string.format(L("%d min ago"), math.floor(s / 60))
	elseif s < 86400 then
		return string.format(L("%d h ago"), math.floor(s / 3600))
	end
	return string.format(L("%d d ago"), math.floor(s / 86400))
end

-- One line for the window: synced with whom and when, or why not yet.
function Sync:StatusText()
	local parts = {}
	if state.answerFrom then
		parts[#parts + 1] = string.format(L("synced with %s %s (%d rows)"), state.answerFrom, ago(state.answerAt),
			state.answerRows or 0)
	elseif state.queryAt then
		if GetServerTime() - state.queryAt < 60 then
			parts[#parts + 1] = L("asking officers for the standings...")
		else
			parts[#parts + 1] = L("no officer answered - nobody online with the ledger")
		end
	else
		parts[#parts + 1] = L("not synced yet")
	end
	if state.lastFrom and state.lastAt > (state.answerAt or 0) then
		parts[#parts + 1] = string.format(L("last change from %s %s"), state.lastFrom, ago(state.lastAt))
	end
	if #queue > 0 then
		parts[#parts + 1] = string.format(L("messages waiting: %d"), #queue) .. (locked() and L(" (chat lockdown)") or "")
	end
	return table.concat(parts, "   ")
end

function Sync:Send(message)
	queue[#queue + 1] = encode(message)
	flush()
end

function Sync:SendEntries(rows)
	self:Send({ k = "E", rows = rows })
end

function Sync:SendValue(kind, key, entry)
	self:Send({ k = "V", kind = kind, key = key, entry = entry })
end

function Sync:SendSettings()
	self:Send({ k = "S", settings = ns.Settings() })
end

-- A row id's hash: a stable number from its characters.
local function hash(id)
	local h = 0
	for i = 1, #id do
		h = (h * 31 + id:byte(i)) % 2147483647
	end
	return h
end

local function month(t)
	return date("!%Y-%m", t)
end

-- month -> { n = rows, h = sum of id hashes }
function Sync:Digest()
	local out = {}
	for id, row in pairs(ns.db.entries) do
		local m = month(row.t)
		local d = out[m]
		if not d then
			d = { n = 0, h = 0 }
			out[m] = d
		end
		d.n = d.n + 1
		d.h = (d.h + hash(id)) % 2147483647
	end
	return out
end

local function differs(a, b)
	return not a or not b or a.n ~= b.n or a.h ~= b.h
end

local myQuery -- the id of our last Q

function Sync:Query()
	local since = math.max(0, ns.Ledger:LatestTime() - QUERY_OVERLAP)
	myQuery = ns.PlayerName() .. ":" .. GetServerTime()
	state.queryAt = GetServerTime()
	self:Send({ k = "Q", since = since, q = myQuery, b = self:Digest() })
end

local VALUE_LISTS = { boss = "bossValues", item = "itemValues", alt = "alts" }

local function mergeValue(kind, key, entry)
	local list = ns.db[VALUE_LISTS[kind] or "itemValues"]
	local current = list[key]
	if type(entry) == "table" and (not current or (entry.t or 0) > (current.t or 0)) then
		list[key] = entry
		return true
	end
	return false
end

local function mergeSettings(incoming, sender)
	local settings = ns.Settings()
	if type(incoming) ~= "table" or (incoming.t or 0) <= (settings.t or 0) then
		return
	end
	for key, value in pairs(incoming) do
		-- Who counts as an officer is the guild master's call.
		if key ~= "officerRank" or ns.IsGuildMaster(sender) then
			settings[key] = value
		end
	end
	ns.Changed()
end

-- The rows a query asks for: since its time, plus every month whose
-- digest differs from ours (a query with a digest).
function Sync:RowsFor(query)
	local since = query.since or 0
	local theirs = type(query.b) == "table" and query.b or nil
	local mine = theirs and self:Digest()
	local rows = {}
	for _, row in pairs(ns.db.entries) do
		if row.t >= since or (theirs and differs(mine[month(row.t)], theirs[month(row.t)])) then
			rows[#rows + 1] = row
		end
	end
	table.sort(rows, function(a, b)
		return a.id < b.id
	end)
	return rows
end

-- Who answers a query: the online officer first by name (not the asker).
-- Everyone works it out the same way from the roster, so one answers at
-- once and the rest stand by - before, each officer online answered after
-- 2-6 s, and a long answer takes longer than that to arrive, so several
-- full answers went to the whole guild.
function Sync:Answerer(asker)
	local officerRank = ns.Settings().officerRank or 1
	local best
	for i = 1, GetNumGuildMembers() or 0 do
		local name, _, rankIndex, _, _, _, _, _, online = GetGuildRosterInfo(i)
		if name and online and not ns.IsSecret(name, rankIndex, online) and rankIndex <= officerRank then
			name = ns.CanonicalName(name)
			if name ~= asker and (not best or name < best) then
				best = name
			end
		end
	end
	return best
end

local FIRST_DELAY = 1
-- The others answer only if nobody has by then (the first one offline,
-- with an empty ledger, or its answer lost).
local STANDBY_DELAY = 30

local function answer(query)
	if answered[query.q] then
		return
	end
	local rows = Sync:RowsFor(query)
	local parts = math.max(1, math.ceil(#rows / CHUNK))
	for part = 1, parts do
		local chunk = {}
		for i = (part - 1) * CHUNK + 1, math.min(part * CHUNK, #rows) do
			chunk[#chunk + 1] = rows[i]
		end
		local message = { k = "R", q = query.q, rows = chunk, part = part, parts = parts }
		if part == parts then
			-- Values, alts, settings and our digest ride on the last part.
			message.bossValues = ns.db.bossValues
			message.itemValues = ns.db.itemValues
			message.alts = ns.db.alts
			message.settings = ns.Settings()
			message.b = Sync:Digest()
		end
		Sync:Send(message)
	end
end

-- After the whole answer: our rows of months where we still differ from
-- the answerer are rows it lacks - send them (ids keep them unique).
local function pushBack(theirs)
	local mine = Sync:Digest()
	local rows = {}
	for id, row in pairs(ns.db.entries) do
		local m = month(row.t)
		if differs(mine[m], theirs[m]) then
			rows[#rows + 1] = row
		end
	end
	if #rows > 0 then
		for i = 1, #rows, CHUNK do
			local chunk = {}
			for j = i, math.min(i + CHUNK - 1, #rows) do
				chunk[#chunk + 1] = rows[j]
			end
			Sync:SendEntries(chunk)
		end
	end
	return #rows
end

function Sync:OnMessage(text, sender)
	local message = decode(text)
	if type(message) ~= "table" then
		return
	end
	sender = ns.CanonicalName(sender)
	if sender == ns.PlayerName() then
		return
	end
	local fromOfficer = ns.IsOfficer(sender)

	if message.k == "Q" then
		-- One officer answers (Answerer); the others only if it doesn't.
		if ns.IsOfficer() and next(ns.db.entries) then
			local first = Sync:Answerer(sender) == ns.PlayerName()
			C_Timer.After(first and FIRST_DELAY or (STANDBY_DELAY + math.random() * 10), function()
				answer(message)
			end)
		end
		return
	end
	if not fromOfficer then
		return
	end
	if message.k ~= "R" then
		state.lastFrom, state.lastAt = sender, GetServerTime()
	end
	if message.k == "E" and type(message.rows) == "table" then
		ns.Ledger:Add(message.rows)
	elseif message.k == "V" then
		if mergeValue(message.kind, message.key, message.entry) then
			ns.Changed()
		end
	elseif message.k == "S" then
		mergeSettings(message.settings, sender)
	elseif message.k == "R" then
		-- One officer's answer is taken (all its parts); others stop theirs.
		local q = message.q or ""
		if answered[q] and answered[q] ~= sender then
			return
		end
		answered[q] = sender
		if type(message.rows) == "table" then
			ns.Ledger:Add(message.rows)
		end
		if q == myQuery then
			if (message.part or 1) == 1 then
				state.answerRows = 0
			end
			state.answerFrom, state.answerAt = sender, GetServerTime()
			state.answerRows = (state.answerRows or 0) + (type(message.rows) == "table" and #message.rows or 0)
		end
		for key, entry in pairs(message.bossValues or {}) do
			mergeValue("boss", key, entry)
		end
		for key, entry in pairs(message.itemValues or {}) do
			mergeValue("item", key, entry)
		end
		for key, entry in pairs(message.alts or {}) do
			mergeValue("alt", key, entry)
		end
		mergeSettings(message.settings, sender)
		ns.Changed()
		if q == myQuery and type(message.b) == "table" and ns.IsOfficer() then
			pushBack(message.b)
		end
	end
end

function Sync:Init()
	comm:RegisterComm(PREFIX, function(_, text, _, sender)
		Sync:OnMessage(text, sender)
	end)
	C_Timer.NewTicker(10, function()
		flush()
		ns.Window:UpdateStatus() -- "5 min ago", the queue
	end)
	-- After login the guild roster (officer ranks) needs a moment.
	C_Timer.After(15, function()
		if IsInGuild() then
			Sync:Query()
		end
	end)
end
