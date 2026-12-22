-- Officers can also award an item by hand (Award item, at the bottom): GP
-- in the ledger (id "loot:m<time>-<n>:<name>", so it shows here like an
-- RCLootCouncil award) and, while SoTRaid records a raid, the raid's loot
-- and awards for the website.
--
-- Loot tab: RCLootCouncil's awards of the last DAYS days, with the GP each
-- cost (the ledger's "loot:<history id>:<name>" row). Hovering an item shows
-- its tooltip.
--
-- RCLootCouncilLootDB.factionrealm[realm][name] = { entries }; an entry's id
-- is "<server time>-<counter>", lootWon the item link, color the response's
-- { r, g, b, a } and class the winner's class file (ml_core.lua TrackAndLogLoot).

local _, ns = ...
local L = _G.SoT.L

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.loot = Tab

local ROWS = 18 -- until the window fits it (Window.lua ns.FitTable)
Tab.BOTTOM = 56 -- Award item
local DAYS = 30
local GP_COLOR = { r = 1, g = 0.55, b = 0.2, a = 1 }

local function itemCell(_, cellFrame, data, _, _, realrow, _, fShow)
	local row = fShow and realrow and data[realrow]
	cellFrame.text:SetText(row and row.link or "")
end

local COLS = {
	{ name = L("Date"), width = 105, sort = ST.SORT_DSC, defaultsort = ST.SORT_DSC },
	{ name = L("Item"), width = 270, DoCellUpdate = itemCell },
	{ name = L("Winner"), width = 150 },
	{ name = L("Response"), width = 140 },
	{ name = L("Boss"), width = 140 },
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
	local since = GetServerTime() - DAYS * 86400
	local gp = gpByHistoryId()
	local db = RCLootCouncilLootDB
	local realms = type(db) == "table" and type(db.factionrealm) == "table" and db.factionrealm or {}
	for _, players in pairs(realms) do
		for name, entries in pairs(type(players) == "table" and players or {}) do
			for _, entry in ipairs(type(entries) == "table" and entries or {}) do
				local t = type(entry.id) == "string" and tonumber(entry.id:match("^(%d+)"))
				local itemName = entry.lootWon and ns.ItemNameFromLink(entry.lootWon)
				if t and t >= since and entry.lootWon and matches(search, itemName, ns.CanonicalName(name),
					tostring(entry.response or ""), tostring(entry.boss or "")) then
					local charged = gp[entry.id]
					rows[#rows + 1] = {
						hid = entry.id,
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
	-- Awards by hand: the ledger's rows (synced and kept, unlike SoTRaid's).
	-- Edits undo the old row and write a new one: the newest live row is
	-- the award; none left = removed.
	local undone = {}
	for _, row in pairs(ns.db.entries) do
		if row.kind == "undo" and row.ref then
			undone[row.ref] = true
		end
	end
	local manual, first = {}, {}
	for id, row in pairs(ns.db.entries) do
		local historyId = row.kind == "loot" and id:match("^loot:(m%d+%-%d+):")
		if historyId then
			first[historyId] = math.min(first[historyId] or row.t, row.t)
			local newest = manual[historyId]
			if not undone[id] and (not newest or row.t > newest.t or (row.t == newest.t and row.id > newest.id)) then
				manual[historyId] = row
			end
		end
	end
	local roster = ns.GuildRoster()
	for historyId, row in pairs(manual) do
		if first[historyId] >= since and row.link
			and matches(search, ns.ItemNameFromLink(row.link), row.name, row.response, row.boss) then
			local member = roster[row.name]
			rows[#rows + 1] = {
				hid = historyId,
				link = row.link,
				cols = {
					{ value = date("%m-%d %H:%M", first[historyId]) },
					{ value = ns.ItemNameFromLink(row.link) or "" },
					{ value = row.name, color = ns.ClassColor(member and member.classFile) },
					{ value = string.format(L("%s (by hand)"), tostring(row.response or "")), color = ns.GREY },
					{ value = tostring(row.boss or "") },
					{ value = gp[historyId] or "", color = GP_COLOR },
				},
			}
		end
	end
	return rows
end

function Tab:Refresh()
	if self.st then
		self.st:SetData(self:Data())
		self.award:SetShown(ns.IsOfficer())
	end
end

local function responses()
	return ns.LootEdit:Responses(false)
end

-- An item link from the box: a shift-clicked link, an item id or a cached
-- item's name (C_Item.GetItemInfo's 2nd value is the link).
local function itemLink(text)
	if text:find("|Hitem:") then
		return text
	end
	local query = tonumber(text) or (text ~= "" and text) or nil
	if not query then
		return nil
	end
	local _, link = C_Item.GetItemInfo(query)
	return link
end

local awardCounter = 0

function Tab:CreateAwardForm(holder)
	local f = CreateFrame("Frame", nil, holder)
	f:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 4)
	f:SetSize(860, 46)

	local boss -- the boss box, made below; the item list follows it
	local function zone()
		return SoTDB.raid and SoTDB.raid.current and SoTDB.raid.current.zone
	end
	local item = ns.ItemBox(f, 220, L("Item (shift-click, id or pick)"), zone, function()
		return boss and boss:GetText()
	end)
	item:SetPoint("BOTTOMLEFT", 8, 6)
	local winner = ns.NameBox(f, 140, L("Winner"))
	winner:SetPoint("LEFT", item, "RIGHT", 12, 0)
	local responseButton = ns.Button(f, "", 140)
	responseButton:SetPoint("LEFT", winner, "RIGHT", 8, 0)
	local responseLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	responseLabel:SetPoint("BOTTOMLEFT", responseButton, "TOPLEFT", 0, 2)
	responseLabel:SetText(L("Response (click: next)"))
	local gpBox = ns.EditBox(f, 60, "GP")
	gpBox:SetPoint("LEFT", responseButton, "RIGHT", 12, 0)
	boss = ns.BossBox(f, 130, L("Boss (empty: trash)"), zone)
	boss:SetPoint("LEFT", gpBox, "RIGHT", 12, 0)
	local awardButton = ns.Button(f, L("Award item"), 100)
	awardButton:SetPoint("LEFT", boss, "RIGHT", 10, 0)
	ns.TabOrder(item, winner, gpBox, boss)

	-- GP follows the item and response until it's typed in by hand.
	local list, index, gpTyped = responses(), 1, false
	local function current()
		return list[index] or list[1]
	end
	local function suggest()
		if gpTyped then
			return
		end
		local link = itemLink(item:GetText())
		local itemGP = link and ns.Pricing:ItemGP(link)
		if itemGP then
			local name = ns.CanonicalName(winner:GetText():match("^%s*(.-)%s*$"))
			local pct = ns.Pricing:AwardPct(current().id, false, name ~= "" and name or nil, ns.ItemIdFromLink(link))
			gpBox:SetText(math.floor(itemGP * pct / 100 + 0.5))
		else
			gpBox:SetText("")
		end
	end
	local function showResponse()
		local response = current()
		local c = response.color
		local text = response.text
		if type(c) == "table" and c[1] then
			text = string.format("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, text)
		end
		responseButton:SetText(text)
	end
	responseButton:SetScript("OnClick", function()
		list = responses()
		index = index % #list + 1
		showResponse()
		suggest()
	end)
	item:SetScript("OnTextChanged", function()
		gpTyped = false
		suggest()
	end)
	gpBox:SetScript("OnTextChanged", function(_, userInput)
		if userInput then
			gpTyped = true
		end
	end)

	awardButton:SetScript("OnClick", function()
		local link = itemLink(item:GetText())
		local name = ns.CanonicalName(winner:GetText():match("^%s*(.-)%s*$"))
		local gp = tonumber(gpBox:GetText())
		if not link then
			ns.Print(L("which item? Shift-click it into the box (or type its id)."))
			return
		end
		if not name then
			ns.Print(L("who won it? Type or pick the winner's name."))
			return
		end
		if not gp or gp < 0 then
			ns.Print(L("GP must be 0 or more."))
			return
		end
		local response = current()
		local bossName = boss:GetText():match("^%s*(.-)%s*$")
		bossName = bossName ~= "" and bossName or nil
		awardCounter = awardCounter + 1
		local id = string.format("m%d-%d", GetServerTime(), awardCounter)
		ns.Ledger:Adjust(name, 0, math.floor(gp), response.text, {
			id = "loot:" .. id .. ":" .. name,
			kind = "loot",
			itemID = ns.ItemIdFromLink(link),
			link = link,
			boss = bossName,
			response = response.text,
			responseID = response.id,
		})
		local recorded = SoTRaid_AddAward and SoTRaid_AddAward({
			id = id,
			link = link,
			winner = name,
			response = response.text,
			responseId = response.id,
			boss = bossName,
		})
		ns.Announce("loot", "%s: %d GP for %s (%s).", name, gp, link, response.text)
		if not recorded then
			ns.Print(L("no raid is being recorded, so the website won't get this item."))
		end
		item:SetText("")
		winner:SetText("")
		item:ClearFocus()
		winner:ClearFocus()
	end)

	showResponse()
	return f
end

-- A text prompt for the right-click menu: apply(text) on Accept / Enter.
StaticPopupDialogs.SOTEPGP_LOOT_PROMPT = {
	text = "%s",
	button1 = ACCEPT,
	button2 = CANCEL,
	hasEditBox = true,
	OnShow = function(self, data)
		local box = self.editBox or self.EditBox
		box:SetText(data and data.default or "")
		box:HighlightText()
	end,
	OnAccept = function(self, data)
		local box = self.editBox or self.EditBox
		data.apply(box:GetText())
	end,
	EditBoxOnEnterPressed = function(self, data)
		data.apply(self:GetText())
		self:GetParent():Hide()
	end,
	EditBoxOnEscapePressed = function(self)
		self:GetParent():Hide()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

StaticPopupDialogs.SOTEPGP_LOOT_REMOVE = {
	text = L("Remove %s from %s?\nIts GP is given back."),
	button1 = YES,
	button2 = NO,
	OnAccept = function(_, hid)
		ns.LootEdit:Remove(hid)
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

local function prompt(text, default, apply)
	StaticPopup_Show("SOTEPGP_LOOT_PROMPT", text, nil, { default = default, apply = apply })
end

local function colored(text, c)
	if type(c) == "table" and c[1] then
		return string.format("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, text)
	end
	return text
end

-- Right-click on an award (officers): remove it, or change the winner,
-- response, boss or GP (LootEdit.lua).
function Tab:ContextMenu(owner, hid)
	local LootEdit = ns.LootEdit
	local award = LootEdit:Get(hid)
	if not award then
		return
	end
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:CreateTitle(award.link or "?")

		local winner = root:CreateButton(L("Winner: ") .. award.winner)
		if IsInRaid() then
			local members = ns.LootCouncil:RaidMembers()
			table.sort(members)
			for _, name in ipairs(members) do
				winner:CreateButton(name, function()
					LootEdit:SetWinner(hid, name)
				end)
			end
			winner:CreateDivider()
		end
		winner:CreateButton(L("Type a name..."), function()
			prompt(L("Winner of ") .. tostring(award.link), award.winner, function(text)
				LootEdit:SetWinner(hid, text)
			end)
		end)

		local response = root:CreateButton(L("Response: ") .. tostring(award.response or "?"))
		for _, r in ipairs(LootEdit:Responses(true)) do
			local label = colored(r.text, r.color) .. (r.isAwardReason and L(" (no GP)") or "")
			response:CreateButton(label, function()
				LootEdit:SetResponse(hid, r)
			end)
		end

		root:CreateButton("Boss: " .. tostring(award.boss or L("trash")), function()
			prompt(L("Boss (empty: trash)"), award.boss or "", function(text)
				LootEdit:SetBoss(hid, text)
			end)
		end)
		root:CreateButton("GP: " .. award.gp, function()
			prompt(L("GP for ") .. tostring(award.link), tostring(award.gp), function(text)
				LootEdit:SetGP(hid, text)
			end)
		end)
		root:CreateDivider()
		root:CreateButton("|cffff5050" .. L("Remove") .. "|r", function()
			StaticPopup_Show("SOTEPGP_LOOT_REMOVE", tostring(award.link), award.winner, hid)
		end)
		_G.SoT.MenuFonts(root)
	end)
end

function Tab:Status()
	return string.format(L("Awards of the last %d days"), DAYS)
end

function Tab:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")
	local search = ns.EditBox(holder, 200, L("Search: item, winner, response, boss"))
	search:SetPoint("TOPLEFT", 8, -18)
	search:SetScript("OnTextChanged", function()
		Tab:Refresh()
	end)
	self.search = search

	local st = ST:CreateST(COLS, ROWS, 16, nil, holder)
	st.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -50)
	self.award = self:CreateAwardForm(holder)
	st:RegisterEvents({
		OnClick = function(rowFrame, _, data, _, _, realrow, _, _, button)
			if button == "RightButton" and realrow and data[realrow] and ns.IsOfficer() then
				Tab:ContextMenu(rowFrame, data[realrow].hid)
				return true
			end
			return false
		end,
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
