-- Logs tab: the ledger row by row, newest first - who got how much EP / GP,
-- when, why and from whom. A search box filters by player, reason, item or
-- type; officers can undo the selected row (Ledger:Undo writes a new row).

local _, ns = ...
local L = _G.SoT.L

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.logs = Tab

local ROWS = 22 -- until the window fits it (Window.lua ns.FitTable)
local LIMIT = 1000 -- newest matching rows shown
local PLUS = { r = 0.3, g = 0.9, b = 0.3, a = 1 }
local MINUS = { r = 1, g = 0.35, b = 0.3, a = 1 }
-- Type and reason in the kind's colour; player and officer in class colours.
local KIND_COLORS = {
	boss = { r = 1, g = 0.82, b = 0, a = 1 },
	bench = { r = 0.6, g = 0.75, b = 1, a = 1 },
	loot = { r = 1, g = 0.55, b = 0.2, a = 1 },
	ep = { r = 0.3, g = 0.9, b = 0.3, a = 1 },
	gp = { r = 1, g = 0.55, b = 0.2, a = 1 },
	decay = { r = 0.7, g = 0.6, b = 0.9, a = 1 },
	undo = MINUS,
}
local REASON_COLORS = {
	boss = { r = 1, g = 0.9, b = 0.6, a = 1 },
	bench = { r = 0.75, g = 0.85, b = 1, a = 1 },
	ep = { r = 0.7, g = 1, b = 0.7, a = 1 },
	gp = { r = 1, g = 0.8, b = 0.6, a = 1 },
	decay = { r = 0.8, g = 0.75, b = 0.95, a = 1 },
	undo = { r = 1, g = 0.65, b = 0.6, a = 1 },
}
local WHITE = { r = 0.9, g = 0.9, b = 0.9, a = 1 }

local function amount(n, undone)
	if n == 0 then
		return { value = 0, color = ns.GREY }
	end
	return { value = n, color = undone and ns.GREY or (n > 0 and PLUS or MINUS) }
end

-- The reason column shows a loot row's item link (hover: tooltip).
local function reasonCell(_, cellFrame, data, _, _, realrow, column, fShow)
	local row = fShow and realrow and data[realrow]
	local text = row and (row.row.link or row.cols[column].value) or ""
	if row and row.undone then
		text = "|cff8c8c8c" .. text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. L(" (undone)") .. "|r"
	end
	cellFrame.text:SetText(text)
	local c = row and (row.undone and ns.GREY or REASON_COLORS[row.row.kind]) or WHITE
	cellFrame.text:SetTextColor(c.r, c.g, c.b, c.a)
end

-- Sorts by the server time; shows it as a date.
local function timeCell(_, cellFrame, data, _, _, realrow, column, fShow)
	local row = fShow and realrow and data[realrow]
	cellFrame.text:SetText(row and date("%Y-%m-%d %H:%M", row.cols[column].value) or "")
	cellFrame.text:SetTextColor(0.8, 0.8, 0.8, 1)
end

local COLS = {
	{ name = L("Time"), width = 115, DoCellUpdate = timeCell, sort = ST.SORT_DSC, defaultsort = ST.SORT_DSC },
	{ name = L("Player"), width = 150 },
	{ name = L("Type"), width = 60 },
	{ name = "EP", width = 55, align = "CENTER" },
	{ name = "GP", width = 55, align = "CENTER" },
	{ name = L("Reason"), width = 290, DoCellUpdate = reasonCell },
	{ name = L("By"), width = 130 },
}

local function matches(row, search)
	if search == "" then
		return true
	end
	for _, field in ipairs({ row.name, row.reason, row.kind, row.boss, row.link and ns.ItemNameFromLink(row.link) }) do
		if type(field) == "string" and field:lower():find(search, 1, true) then
			return true
		end
	end
	return false
end

function Tab:Data()
	local search = self.search and self.search:GetText():lower() or ""
	local undone = {}
	for _, row in pairs(ns.db.entries) do
		if row.kind == "undo" and row.ref then
			undone[row.ref] = true
		end
	end
	local roster = ns.GuildRoster()
	local function classColor(name)
		local member = name and roster[name]
		return ns.ClassColor(member and member.classFile)
	end
	local rows, total = {}, 0
	for _, row in ipairs(ns.Ledger:Recent()) do
		if matches(row, search) then
			total = total + 1
			if #rows < LIMIT then
				local isUndone = undone[row.id] or false
				rows[#rows + 1] = {
					row = row,
					undone = isUndone,
					cols = {
						{ value = row.t or 0 },
						{ value = row.name, color = isUndone and ns.GREY or classColor(row.name) },
						{ value = row.kind, color = isUndone and ns.GREY or KIND_COLORS[row.kind] },
						amount(row.ep, isUndone),
						amount(row.gp, isUndone),
						{ value = row.reason or row.boss or "" },
						{ value = row.by or "", color = classColor(row.by) or ns.GREY },
					},
				}
			end
		end
	end
	self.total = total
	return rows
end

function Tab:Selected()
	local realrow = self.st and self.st:GetSelection()
	local data = realrow and self.st.data and self.st.data[realrow]
	return data
end

function Tab:UpdateUndo()
	local data = self:Selected()
	self.undo:SetShown(ns.IsOfficer())
	self.undo:SetEnabled(data ~= nil and not data.undone and data.row.kind ~= "undo")
end

function Tab:Refresh()
	if not self.st then
		return
	end
	local selected = self:Selected()
	self.st:ClearSelection()
	self.st:SetData(self:Data())
	-- Keep the selection on the same row after new rows arrive.
	if selected then
		for i, data in ipairs(self.st.data) do
			if data.row.id == selected.row.id then
				self.st:SetSelection(i)
				break
			end
		end
	end
	self:UpdateUndo()
end

function Tab:Status()
	local total = self.total or 0
	return string.format(L("%d rows"), total) .. (total > LIMIT and string.format(L(", newest %d shown"), LIMIT) or "")
end

StaticPopupDialogs.SOTEPGP_UNDO = {
	text = L("Undo this row?\n%s"),
	button1 = YES,
	button2 = NO,
	OnAccept = function(_, id)
		local row, err = ns.Ledger:Undo(id)
		if row then
			ns.Announce("undo", "undone: %s %+d EP %+d GP (%s).", row.name, row.ep, row.gp, tostring(row.reason))
		else
			ns.Print(L("can't undo: %s"), tostring(err))
		end
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

function Tab:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")

	local search = ns.EditBox(holder, 200, L("Search: player, reason, item, type"))
	search:SetPoint("TOPLEFT", 8, -18)
	search:SetScript("OnTextChanged", function()
		Tab:Refresh()
	end)
	self.search = search

	local undo = ns.Button(holder, L("Undo selected"), 120)
	undo:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -8, -16)
	undo:SetScript("OnClick", function()
		local data = Tab:Selected()
		if data then
			local row = data.row
			StaticPopup_Show("SOTEPGP_UNDO", string.format("%s  %s  %+d EP  %+d GP  (%s)", date("%Y-%m-%d %H:%M", row.t or 0),
				row.name, row.ep, row.gp, row.reason or row.kind), nil, row.id)
		end
	end)
	self.undo = undo

	local st = ST:CreateST(COLS, ROWS, 16, nil, holder)
	st.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -50)
	st:EnableSelection(true)
	st:RegisterEvents({
		OnClick = function()
			-- lib-st selects the row first when this returns false; check after.
			C_Timer.After(0, function()
				Tab:UpdateUndo()
			end)
			return false
		end,
		OnEnter = function(_, cellFrame, data, _, _, realrow, column)
			if realrow and column == 6 and data[realrow] then
				ns.LinkTooltip(cellFrame, data[realrow].row.link)
			end
			return false
		end,
		OnLeave = function()
			GameTooltip:Hide()
			return false
		end,
	})
	self.holder, self.st = holder, st
	return holder
end
