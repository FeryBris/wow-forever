-- The ledger: SoT_EPGPDB.entries[id] = { id, t, name, ep, gp, kind, reason,
-- boss, encounterID, difficulty, itemID, link, response, by, ref }.
--
-- kind: "boss" (EP for a kill), "bench" (EP for a kill, on the bench),
-- "ep" / "gp" (by hand), "loot" (GP for an RCLootCouncil award),
-- "decay", "undo" (reverses the row in ref).
-- name is the main when the player is a linked alt; char is then the alt
-- (ns.MainOf, Core.lua).
-- Rows are never changed or deleted: a mistake is undone by a new row.

local _, ns = ...
local L = _G.SoT.L

local Ledger = {}
ns.Ledger = Ledger

local counter = 0

-- Unique across officers: time, who wrote it, a counter.
function Ledger:NewId(prefix)
	counter = counter + 1
	return string.format("%s:%d:%s:%d", prefix, GetServerTime(), ns.PlayerName() or "?", counter)
end

-- A number the ledger can add up: not nil, NaN or infinite.
local function finite(v)
	v = tonumber(v)
	return v and v == v and v > -1e9 and v < 1e9 and v or nil
end

-- A server time (seconds since 1970), up to the year 2100.
local function timestamp(v)
	v = tonumber(v)
	return v and v == v and v > 0 and v < 4102444800 and v or nil
end

-- A row every client can sum, sort and show. One without a time or with
-- a broken amount (a bug, an old version) would be kept for good and break
-- the ledger on every client that stored it - it is never stored.
function Ledger:Valid(row)
	return type(row) == "table"
		and type(row.id) == "string" and row.id ~= ""
		and type(row.name) == "string" and row.name ~= ""
		and (row.kind == nil or type(row.kind) == "string")
		and timestamp(row.t) ~= nil
		and (row.ep == nil or finite(row.ep) ~= nil)
		and (row.gp == nil or finite(row.gp) ~= nil)
end

-- Stores rows not seen yet. Returns the rows that were new.
function Ledger:Add(rows)
	local added = {}
	if type(rows) ~= "table" then
		return added
	end
	for _, row in ipairs(rows) do
		if self:Valid(row) and not ns.db.entries[row.id] then
			row.t = timestamp(row.t)
			row.ep = finite(row.ep) or 0
			row.gp = finite(row.gp) or 0
			ns.db.entries[row.id] = row
			added[#added + 1] = row
		elseif type(row) == "table" and not ns.db.entries[row.id or ""] then
			ns.droppedRows = (ns.droppedRows or 0) + 1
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

-- A linked alt answers with its main's standing.
function Ledger:StandingOf(name)
	return self:Standings()[ns.MainOf(name)] or { ep = 0, gp = 0, pr = self:PR(0, 0) }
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
	local char = ns.CanonicalName(name)
	local row = {
		t = GetServerTime(),
		name = ns.MainOf(char),
		ep = 0,
		gp = 0,
		kind = kind,
		by = ns.PlayerName(),
	}
	if row.name ~= char then
		row.char = char
	end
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

-- The week a decay belongs to (UTC, weeks from Monday).
function Ledger:DecayWeek(t)
	return date("!%Y-W%W", t or GetServerTime())
end

-- The decay already done this week, if any: { by, t, rows }.
function Ledger:DecayThisWeek()
	local prefix = "decay:" .. self:DecayWeek() .. ":"
	local found
	for id, row in pairs(ns.db.entries) do
		if id:sub(1, #prefix) == prefix then
			found = found or { by = row.by, t = row.t, rows = 0 }
			found.rows = found.rows + 1
		end
	end
	return found
end

-- Decay: everyone with a standing loses pct % of EP and GP, as rows.
-- One decay a week: its ids are the week's, so a second click, or two
-- officers deciding at once, write the same rows once. extra: a further
-- decay in the same week, on purpose (/sot epgp decay force).
function Ledger:Decay(pct, extra)
	local prefix = extra and self:NewId("decay") or ("decay:" .. self:DecayWeek())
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
		return nil, L("no row ") .. tostring(id)
	end
	local undoId = "undo:" .. id
	if ns.db.entries[undoId] then
		return nil, L("already undone")
	end
	local undo = base("undo", row.name, { ref = id, reason = "Undo " .. (row.reason or row.kind), itemID = row.itemID })
	-- On the very standing the row went to, even if that name is an alt now.
	undo.name, undo.char = row.name, row.char
	undo.ep, undo.gp, undo.id = -row.ep, -row.gp, undoId
	return self:Write({ undo })[1]
end

-- Rows newest first, optionally of one player.
-- current: leave out undo rows and the rows they undid (what still counts).
function Ledger:Recent(name, limit, current)
	local list = {}
	local entries = ns.db.entries
	for id, row in pairs(entries) do
		if (not name or row.name == name)
			and not (current and (row.kind == "undo" or entries["undo:" .. id])) then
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

-- Links an alt to a main (officers), or removes the link (main nil). The
-- alt's standing so far moves to the main; removing a link moves nothing
-- back (the main keeps it). Returns the link, or nil and why not.
function Ledger:SetAlt(alt, main)
	alt = ns.CanonicalName(alt)
	main = main and ns.MainOf(main) or nil
	if not alt then
		return nil, L("no alt name")
	end
	if main == alt then
		return nil, L("a character can't be its own alt")
	end
	if main and next(ns.AltsOf(alt)) then
		return nil, string.format(L("%s is a main with alts of its own"), alt)
	end
	-- Newer than the link we have, even within the same second (newest t
	-- wins on every client).
	local old = ns.db.alts[alt]
	local t = math.max(GetServerTime(), (old and old.t or 0) + 1)
	local link = { main = main or false, by = ns.PlayerName(), t = t }
	ns.db.alts[alt] = link
	-- What the alt had so far moves to the main: two rows, so the history
	-- shows it and it can be undone.
	local had = main and self:Standings()[alt]
	if had and (had.ep ~= 0 or had.gp ~= 0) then
		local id = self:NewId("alt")
		local reason = "Alt " .. alt .. " linked to " .. main
		local from = base("ep", alt, { reason = reason })
		from.name, from.char = alt, nil
		from.ep, from.gp, from.id = -had.ep, -had.gp, id .. ":from"
		local to = base("ep", main, { reason = reason })
		to.char = alt
		to.ep, to.gp, to.id = had.ep, had.gp, id .. ":to"
		self:Write({ from, to })
	end
	ns.Changed()
	ns.Sync:SendValue("alt", alt, link)
	return link
end
