-- Loot tab: RCLootCouncil's awards of the last DAYS days, with the GP each
-- cost (the ledger's "loot:<history id>:<name>" row). Hovering an item shows
-- its tooltip.
--
-- RCLootCouncilLootDB.factionrealm[realm][name] = { entries }; an entry's id
-- is "<server time>-<counter>", lootWon the item link, color the response's
-- { r, g, b, a } and class the winner's class file (ml_core.lua TrackAndLogLoot).

local _, ns = ...

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.loot = Tab

local ROWS = 22
local DAYS = 30
local GP_COLOR = { r = 1, g = 0.55, b = 0.2, a = 1 }

local function itemCell(_, cellFrame, data, _, _, realrow, _, fShow)
	local row = fShow and realrow and data[realrow]
	cellFrame.text:SetText(row and row.link or "")
end

local COLS = {
	{ name = "Date", width = 105, sort = ST.SORT_DSC, defaultsort = ST.SORT_DSC },
	{ name = "Item", width = 270, DoCellUpdate = itemCell },
	{ name = "Winner", width = 150 },
	{ name = "Response", width = 140 },
	{ name = "Boss", width = 140 },
	{ name = "GP", width = 50, align = "RIGHT" },
}

-- GP charged per RCLootCouncil history id.
local function gpByHistoryId()
	local out = {}
	for _, row in pairs(ns.db.entries) do
		if row.kind == "loot" then
			local historyId = row.id:match("^loot:(.-):")
			if historyId then
				out[historyId] = (out[historyId] or 0) + row.gp
			end
		elseif row.kind == "undo" and row.ref then
			local historyId = row.ref:match("^loot:(.-):")
			if historyId then
				out[historyId] = (out[historyId] or 0) + row.gp
			end
		end
	end
	return out
end

local function color(c)
	if type(c) == "table" and c[1] then
		return { r = c[1], g = c[2], b = c[3], a = c[4] or 1 }
	end
	return nil
end

local function matches(search, ...)
	if search == "" then
		return true
	end
	for i = 1, select("#", ...) do
		local field = select(i, ...)
		if type(field) == "string" and field:lower():find(search, 1, true) then
			return true
		end
	end
	return false
end

function Tab:Data()
	local search = self.search and self.search:GetText():lower() or ""
	local rows = {}
	local db = RCLootCouncilLootDB
	if type(db) ~= "table" or type(db.factionrealm) ~= "table" then
		return rows
	end
	local since = GetServerTime() - DAYS * 86400
	local gp = gpByHistoryId()
	for _, players in pairs(db.factionrealm) do
		for name, entries in pairs(type(players) == "table" and players or {}) do
			for _, entry in ipairs(type(entries) == "table" and entries or {}) do
				local t = type(entry.id) == "string" and tonumber(entry.id:match("^(%d+)"))
				local itemName = entry.lootWon and ns.ItemNameFromLink(entry.lootWon)
				if t and t >= since and entry.lootWon and matches(search, itemName, ns.CanonicalName(name),
					tostring(entry.response or ""), tostring(entry.boss or "")) then
					local charged = gp[entry.id]
					rows[#rows + 1] = {
						link = entry.lootWon,
						cols = {
							{ value = date("%m-%d %H:%M", t) },
							{ value = itemName or "" },
							{ value = ns.CanonicalName(name), color = ns.ClassColor(entry.class) },
							{ value = tostring(entry.response or ""), color = color(entry.color) },
							{ value = tostring(entry.boss or "") },
							{ value = charged or "", color = GP_COLOR },
						},
					}
				end
			end
		end
	end
	return rows
end

function Tab:Refresh()
	if self.st then
		self.st:SetData(self:Data())
	end
end

function Tab:Status()
	return "RCLootCouncil's awards of the last " .. DAYS .. " days. GP: what SoTEPGP charged."
end

function Tab:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")
	local search = ns.EditBox(holder, 200, "Search: item, winner, response, boss")
	search:SetPoint("TOPLEFT", 8, -18)
	search:SetScript("OnTextChanged", function()
		Tab:Refresh()
	end)
	self.search = search

	local st = ST:CreateST(COLS, ROWS, 16, nil, holder)
	st.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -50)
	st:RegisterEvents({
		OnEnter = function(_, cellFrame, data, _, _, realrow, column)
			if realrow and column == 2 and data[realrow] then
				ns.LinkTooltip(cellFrame, data[realrow].link)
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
