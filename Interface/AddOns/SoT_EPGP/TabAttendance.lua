-- Attendance tab: raid nights and boss kills per player, from the ledger's
-- boss EP rows (kind "boss" and "bench", id "boss:<encounterID>:<YYYYMMDD>:..."
-- - LootCouncil:AwardBoss). The ledger is synced and kept, so everyone sees
-- the same numbers, bench included; a night counts once a boss died with EP.
-- Undone rows don't count.

local _, ns = ...
local L = _G.SoT.L

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.attendance = Tab

local ROWS = 20 -- until the window fits it (Window.lua ns.FitTable)
local PERIODS = { 30, 90, 0 } -- days; 0 = everything in the ledger
local GOOD = { r = 0.3, g = 0.9, b = 0.3, a = 1 }
local FAIR = { r = 1, g = 0.82, b = 0, a = 1 }
local POOR = { r = 1, g = 0.35, b = 0.3, a = 1 }
local BENCH = { r = 0.6, g = 0.75, b = 1, a = 1 }
local LAST = { r = 0.9, g = 0.9, b = 0.9, a = 1 }

local function rankCell(_, cellFrame, data, _, _, realrow, _, fShow)
	local row = fShow and realrow and data[realrow]
	cellFrame.text:SetText(row and row.rankName or "")
	cellFrame.text:SetTextColor(0.8, 0.8, 0.8, 1)
end

local function pctCell(_, cellFrame, data, _, _, realrow, column, fShow)
	local row = fShow and realrow and data[realrow]
	local cell = row and row.cols[column]
	cellFrame.text:SetText(cell and (cell.value .. " %") or "")
	local c = cell and cell.color or ns.GREY
	cellFrame.text:SetTextColor(c.r, c.g, c.b, c.a)
end

-- Default order: % (high first), then raid nights, boss kills, name.
local COLS = {
	{ name = L("Name"), width = 190, defaultsort = ST.SORT_ASC },
	{ name = L("Rank"), width = 150, DoCellUpdate = rankCell, defaultsort = ST.SORT_ASC, sortnext = 1 },
	{ name = L("Attendance"), width = 95, align = "RIGHT", DoCellUpdate = pctCell,
		sort = ST.SORT_DSC, defaultsort = ST.SORT_DSC, sortnext = 4 },
	{ name = L("Raids"), width = 75, align = "RIGHT", defaultsort = ST.SORT_DSC, sortnext = 5 },
	{ name = L("Bosses"), width = 75, align = "RIGHT", defaultsort = ST.SORT_DSC, sortnext = 1 },
	{ name = L("Bench"), width = 70, align = "RIGHT", defaultsort = ST.SORT_DSC, sortnext = 1 },
	{ name = L("Last raid"), width = 110, align = "CENTER", defaultsort = ST.SORT_DSC, sortnext = 1 },
}

function Tab:Days()
	local options = ns.Tabs.epgp:Options()
	if options.attendanceDays == nil then
		options.attendanceDays = 30
	end
	return options.attendanceDays
end

-- totals = { nights = n, kills = n }; players[name] = { nights, kills, bench }
-- in the period; last[name] = time of their newest boss EP row ever.
function Tab:Count()
	local days = self:Days()
	local since = days > 0 and (GetServerTime() - days * 86400) or 0
	local undone = {}
	for _, row in pairs(ns.db.entries) do
		if row.kind == "undo" and row.ref then
			undone[row.ref] = true
		end
	end
	local nights, kills, players, last = {}, {}, {}, {}
	for id, row in pairs(ns.db.entries) do
		local encounter, night = id:match("^boss:([^:]+):(%d+)")
		if night and (row.kind == "boss" or row.kind == "bench") and not undone[id] then
			last[row.name] = math.max(last[row.name] or 0, row.t or 0)
			if (row.t or 0) >= since then
				local kill = encounter .. ":" .. night
				nights[night] = true
				kills[kill] = true
				local p = players[row.name]
				if not p then
					p = { nights = {}, kills = {}, benchNights = {} }
					players[row.name] = p
				end
				if row.kind == "boss" then
					p.nights[night] = true
					p.kills[kill] = true
				else
					p.benchNights[night] = true
				end
			end
		end
	end
	local out = {}
	for name, p in pairs(players) do
		local attended, bench = ns.Count(p.nights), 0
		for night in pairs(p.benchNights) do
			if not p.nights[night] then
				bench = bench + 1
			end
		end
		out[name] = { nights = attended + bench, kills = ns.Count(p.kills), bench = bench }
	end
	return { nights = ns.Count(nights), kills = ns.Count(kills) }, out, last
end

function Tab:Data()
	local options = ns.Tabs.epgp:Options()
	local totals, players, last = self:Count()
	self.totals = totals
	local roster = ns.GuildRoster()
	local names = {}
	for name, member in pairs(roster) do
		names[name] = member
	end
	for name in pairs(last) do
		names[name] = names[name] or false
	end
	local maxLevel = options.maxOnly and ns.MaxLevel() or nil
	local rows = {}
	for name, member in pairs(names) do
		if not maxLevel or (member and member.level == maxLevel) then
			local p = players[name]
			local pct = (p and totals.nights > 0) and math.floor(p.nights * 100 / totals.nights + 0.5) or 0
			local color = not p and ns.GREY or (pct >= 75 and GOOD) or (pct >= 50 and FAIR) or POOR
			rows[#rows + 1] = {
				rankName = member and member.rankName or "",
				cols = {
					{ value = name, color = ns.ClassColor(member and member.classFile) or ns.GREY },
					{ value = member and member.rankIndex or 99 },
					{ value = pct, color = color },
					{ value = p and p.nights or 0, color = not p and ns.GREY or nil },
					{ value = p and p.kills or 0, color = not p and ns.GREY or nil },
					{ value = p and p.bench or 0, color = (p and p.bench > 0) and BENCH or ns.GREY },
					-- Ever, not just in the period: grey once it's outside it.
					{ value = last[name] and date("%Y-%m-%d", last[name]) or "", color = p and LAST or ns.GREY },
				},
			}
		end
	end
	return rows
end

function Tab:Refresh()
	if not self.st then
		return
	end
	self.st:SetData(self:Data())
	self.maxOnly:SetChecked(ns.Tabs.epgp:Options().maxOnly)
	local days = self:Days()
	for value, button in pairs(self.periods) do
		if value == days then
			button:LockHighlight()
		else
			button:UnlockHighlight()
		end
	end
end

function Tab:Status()
	local totals = self.totals or self:Count()
	local days = self:Days()
	return string.format(L("%d raids, %d boss kills %s"),
		totals.nights, totals.kills, days > 0 and string.format(L("in the last %d days"), days) or L("in the ledger"))
end

function Tab:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")
	local options = ns.Tabs.epgp:Options()

	local maxOnly = ns.CheckBox(holder, L("Only max level"), options.maxOnly, function(value)
		options.maxOnly = value
		ns.Window:Refresh()
	end)
	maxOnly:SetPoint("TOPLEFT", 0, -4)
	self.maxOnly = maxOnly

	self.periods = {}
	local previous
	for _, days in ipairs(PERIODS) do
		local button = ns.Button(holder, days > 0 and string.format(L("%d days"), days) or L("All"), 70)
		if previous then
			button:SetPoint("LEFT", previous, "RIGHT", 4, 0)
		else
			button:SetPoint("LEFT", maxOnly, "RIGHT", 140, 0)
		end
		button:SetScript("OnClick", function()
			options.attendanceDays = days
			ns.Window:Refresh()
		end)
		self.periods[days] = button
		previous = button
	end

	local st = ST:CreateST(COLS, ROWS, 16, nil, holder)
	st.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -50)
	self.holder, self.st = holder, st
	return holder
end
