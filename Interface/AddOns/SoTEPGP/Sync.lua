-- Ledger sync over the guild addon channel.
--
-- AceComm-3.0 (splits long messages), AceSerializer-3.0 and LibDeflate come
-- with RCLootCouncil, which talks the same way on Forever. Messages:
--   E  new rows                       (officers -> guild)
--   V  a boss EP / item price         (officers -> guild)
--   S  settings                       (officers -> guild)
--   Q  "rows since t?"                (anyone, at login)
--   R  the answer: rows, values, settings (one officer answers)
-- Only an officer's E / V / S / R is accepted; ids keep rows unique.
-- During chat messaging lockdown (12.0: C_ChatInfo.InChatMessagingLockdown,
-- doc) messages wait in a queue.

local _, ns = ...

local PREFIX = "SoTEPGP"
local QUERY_OVERLAP = 86400 -- ask for a day more than our newest row

-- Our own object with AceComm embedded, so the registration is ours alone.
local comm = LibStub("AceComm-3.0"):Embed({})
local Serializer = LibStub("AceSerializer-3.0")
local Deflate = LibStub("LibDeflate")

local Sync = {}
ns.Sync = Sync

local queue = {}
local answered = {} -- query id -> someone already answered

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

function Sync:Query()
	local since = math.max(0, ns.Ledger:LatestTime() - QUERY_OVERLAP)
	self:Send({ k = "Q", since = since, q = ns.PlayerName() .. ":" .. GetServerTime() })
end

local function mergeValue(kind, key, entry)
	local list = kind == "boss" and ns.db.bossValues or ns.db.itemValues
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

local function answer(query)
	if answered[query.q] then
		return
	end
	local rows = {}
	for _, row in pairs(ns.db.entries) do
		if row.t >= (query.since or 0) then
			rows[#rows + 1] = row
		end
	end
	Sync:Send({
		k = "R",
		q = query.q,
		rows = rows,
		bossValues = ns.db.bossValues,
		itemValues = ns.db.itemValues,
		settings = ns.Settings(),
	})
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
		-- One officer answers: wait a moment, unless someone else did.
		if ns.IsOfficer() and next(ns.db.entries) then
			C_Timer.After(2 + math.random() * 4, function()
				answer(message)
			end)
		end
		return
	end
	if not fromOfficer then
		return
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
		answered[message.q or ""] = true
		if type(message.rows) == "table" then
			ns.Ledger:Add(message.rows)
		end
		for key, entry in pairs(message.bossValues or {}) do
			mergeValue("boss", key, entry)
		end
		for key, entry in pairs(message.itemValues or {}) do
			mergeValue("item", key, entry)
		end
		mergeSettings(message.settings, sender)
		ns.Changed()
	end
end

function Sync:Init()
	comm:RegisterComm(PREFIX, function(_, text, _, sender)
		Sync:OnMessage(text, sender)
	end)
	C_Timer.NewTicker(10, flush)
	-- After login the guild roster (officer ranks) needs a moment.
	C_Timer.After(15, function()
		if IsInGuild() then
			Sync:Query()
		end
	end)
end
