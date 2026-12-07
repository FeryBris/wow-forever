-- The ledger: SoT_EPGPDB.entries[id] = { id, t, name, ep, gp, kind, reason,
-- boss, encounterID, difficulty, itemID, link, response, by, ref }.
--
-- kind: "boss" (EP for a kill), "bench" (EP for a kill, on the bench),
-- "ep" / "gp" (by hand), "loot" (GP for an RCLootCouncil award),
-- "decay", "undo" (reverses the row in ref).
-- Rows are never changed or deleted: a mistake is undone by a new row.

local _, ns = ...

local Ledger = {}
ns.Ledger = Ledger

local counter = 0

-- Unique across officers: time, who wrote it, a counter.
function Ledger:NewId(prefix)
	counter = counter + 1
	return string.format("%s:%d:%s:%d", prefix, GetServerTime(), ns.PlayerName() or "?", counter)
end

-- Stores rows not seen yet. Returns the rows that were new.
function Ledger:Add(rows)
	local added = {}
	for _, row in ipairs(rows) do
		if type(row) == "table" and row.id and row.name and not ns.db.entries[row.id] then
			row.ep = tonumber(row.ep) or 0
			row.gp = tonumber(row.gp) or 0
			ns.db.entries[row.id] = row
			added[#added + 1] = row
		end
	end
	if #added > 0 then
		ns.Changed()
	end
	return added
end

-- Writes our own rows and sends them to the guild.
function Ledger:Write(rows)
	local added = self:Add(rows)
	if #added > 0 then
		ns.Sync:SendEntries(added)
	end
	return added
end

-- name -> { ep, gp, pr }
function Ledger:Standings()
	if ns.standingsCache then
		return ns.standingsCache
	end
	local out = {}
	for _, row in pairs(ns.db.entries) do
		local s = out[row.name]
		if not s then
			s = { ep = 0, gp = 0 }
			out[row.name] = s
		end
		s.ep = s.ep + row.ep
		s.gp = s.gp + row.gp
	end
	local settings = ns.Settings()
	for _, s in pairs(out) do
		s.pr = self:PR(s.ep, s.gp, settings)
	end
	ns.standingsCache = out
	return out
end

function Ledger:PR(ep, gp, settings)
	settings = settings or ns.Settings()
	if ep < (settings.minEP or 0) then
		return 0
	end
	local divisor = gp + (settings.baseGP or 0)
	if divisor <= 0 then
		return 0
	end
	return ep / divisor
end

function Ledger:StandingOf(name)
	return self:Standings()[ns.CanonicalName(name)] or { ep = 0, gp = 0, pr = self:PR(0, 0) }
end

function Ledger:LatestTime()
	local latest = 0
	for _, row in pairs(ns.db.entries) do
		if row.t > latest then
			latest = row.t
		end
	end
	return latest
end

local function base(kind, name, fields)
	local row = {
		t = GetServerTime(),
		name = ns.CanonicalName(name),
		ep = 0,
		gp = 0,
		kind = kind,
		by = ns.PlayerName(),
	}
	for k, v in pairs(fields or {}) do
		row[k] = v
	end
	return row
end

-- EP to several players at once. idPrefix makes the ids: the same prefix
-- from two officers (a boss kill both saw) writes the same rows once.
function Ledger:AwardEP(names, amount, kind, idPrefix, fields)
	local rows = {}
	for _, name in ipairs(names) do
		local row = base(kind, name, fields)
		row.ep = amount
		row.id = idPrefix .. ":" .. row.name
		rows[#rows + 1] = row
	end
	return self:Write(rows)
end

function Ledger:Adjust(name, ep, gp, reason, fields)
	local row = base((gp ~= 0 and ep == 0) and "gp" or "ep", name, fields)
	row.ep = ep or 0
	row.gp = gp or 0
	row.reason = reason
	row.id = row.id or self:NewId(row.kind)
	return self:Write({ row })[1]
end

-- Decay: everyone with a standing loses pct % of EP and GP, as rows.
function Ledger:Decay(pct)
	local prefix = self:NewId("decay")
	local rows = {}
	for name, s in pairs(self:Standings()) do
		local ep = -math.floor(s.ep * pct / 100)
		local gp = -math.floor(s.gp * pct / 100)
		if ep ~= 0 or gp ~= 0 then
			local row = base("decay", name, { reason = pct .. " % decay" })
			row.ep, row.gp = ep, gp
			row.id = prefix .. ":" .. name
			rows[#rows + 1] = row
		end
	end
	return self:Write(rows)
end

-- Undo: a row with the opposite amounts. A row is undone once.
function Ledger:Undo(id)
	local row = ns.db.entries[id]
	if not row then
		return nil, "no row " .. tostring(id)
	end
	local undoId = "undo:" .. id
	if ns.db.entries[undoId] then
		return nil, "already undone"
	end
	local undo = base("undo", row.name, { ref = id, reason = "Undo " .. (row.reason or row.kind), itemID = row.itemID })
	undo.ep, undo.gp, undo.id = -row.ep, -row.gp, undoId
	return self:Write({ undo })[1]
end

-- Rows newest first, optionally of one player.
function Ledger:Recent(name, limit)
	local list = {}
	for _, row in pairs(ns.db.entries) do
		if not name or row.name == name then
			list[#list + 1] = row
		end
	end
	table.sort(list, function(a, b)
		if a.t ~= b.t then
			return a.t > b.t
		end
		return a.id > b.id
	end)
	if limit then
		for i = #list, limit + 1, -1 do
			list[i] = nil
		end
	end
	return list
end
