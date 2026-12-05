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

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.loot = Tab

local ROWS = 18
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
	local roster = ns.GuildRoster()
	for id, row in pairs(ns.db.entries) do
		local historyId = row.kind == "loot" and id:match("^loot:(m%d+%-%d+):")
		if historyId and (row.t or 0) >= since and row.link
			and matches(search, ns.ItemNameFromLink(row.link), row.name, row.response, row.boss) then
			local member = roster[row.name]
			rows[#rows + 1] = {
				link = row.link,
				cols = {
					{ value = date("%m-%d %H:%M", row.t) },
					{ value = ns.ItemNameFromLink(row.link) or "" },
					{ value = row.name, color = ns.ClassColor(member and member.classFile) },
					{ value = tostring(row.response or "") .. " (by hand)", color = ns.GREY },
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

-- RCLootCouncil's responses (its buttons: "Mainspec", ...) by index.
local function responses()
	local list = {}
	local addon = LibStub("AceAddon-3.0"):GetAddon("RCLootCouncil", true)
	if addon then
		local ok, n = pcall(addon.GetNumButtons, addon, "default")
		for i = 1, (ok and tonumber(n)) or 0 do
			local okResponse, response = pcall(addon.GetResponse, addon, "default", i)
			if okResponse and type(response) == "table" and response.text then
				list[#list + 1] = { id = i, text = response.text, color = response.color }
			end
		end
	end
	if #list == 0 then
		list[1] = { id = 1, text = "Awarded" }
	end
	return list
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

	local item = ns.EditBox(f, 220, "Item (shift-click it, or its id)")
	item:SetPoint("BOTTOMLEFT", 8, 6)
	local winner = ns.EditBox(f, 140, "Winner")
	winner:SetPoint("LEFT", item, "RIGHT", 12, 0)
	local responseButton = ns.Button(f, "", 140)
	responseButton:SetPoint("LEFT", winner, "RIGHT", 8, 0)
	local responseLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	responseLabel:SetPoint("BOTTOMLEFT", responseButton, "TOPLEFT", 0, 2)
	responseLabel:SetText("Response (click: next)")
	local gpBox = ns.EditBox(f, 60, "GP")
	gpBox:SetPoint("LEFT", responseButton, "RIGHT", 12, 0)
	local boss = ns.EditBox(f, 130, "Boss (empty: trash)")
	boss:SetPoint("LEFT", gpBox, "RIGHT", 12, 0)
	local awardButton = ns.Button(f, "Award item", 100)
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
			gpBox:SetText(math.floor(itemGP * ns.Pricing:ResponsePct(current().id) / 100 + 0.5))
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
	-- Shift-clicking an item while the box has focus puts its link in.
	hooksecurefunc("ChatEdit_InsertLink", function(link)
		if item:HasFocus() and type(link) == "string" and link:find("|Hitem:") then
			item:SetText(link)
		end
	end)

	awardButton:SetScript("OnClick", function()
		local link = itemLink(item:GetText())
		local name = ns.CanonicalName(winner:GetText())
		local gp = tonumber(gpBox:GetText())
		if not link then
			ns.Print("which item? Shift-click it into the box (or type its id).")
			return
		end
		if name == "" then
			ns.Print("who won it? Type the winner's name.")
			return
		end
		if not gp or gp < 0 then
			ns.Print("GP must be 0 or more.")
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
		})
		local recorded = SoTRaid_AddAward and SoTRaid_AddAward({
			id = id,
			link = link,
			winner = name,
			response = response.text,
			responseId = response.id,
			boss = bossName,
		})
		ns.Print("%s: %d GP for %s (%s)%s.", name, gp, link, response.text,
			recorded and "" or " - no raid is being recorded, so the website won't get this item")
		item:SetText("")
		winner:SetText("")
		item:ClearFocus()
		winner:ClearFocus()
	end)

	showResponse()
	return f
end

function Tab:Status()
	return "Awards of the last " .. DAYS .. " days (RCLootCouncil and by hand). GP: what SoTEPGP charged."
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
	self.award = self:CreateAwardForm(holder)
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
