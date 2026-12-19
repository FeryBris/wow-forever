-- The guild's BiS lists in a window: /sotbis, /sot bis, /bis (other BiS
-- addons use /bis too; the game gives it to one of them).
--
-- SoT_WebData.bisLists = { { class = "Warrior", spec = "Fury", items = { { id,
-- slot, name, source, zone, token, enchant, note } } } } - from the website,
-- in the sheet's order. Opens on this character's own list (myBis), else its
-- class's first. Plain frames, as ForeverBiS builds its own.
--
-- A row: slot, item (hover: its tooltip, shift-click: link), where it comes
-- from, enchant, and on the character's own list whether it has the item.

local _, SoT = ...
local Bis = SoT.bis

local Window = {}
SoT.bisWindow = Window

local WIDTH, ROW_HEIGHT, TOP = 900, 24, 116
local PAD = 14
local LIST_BUTTONS = 6
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
-- x and width of the columns
local COLUMNS = {
	slot = { 0, 86 },
	name = { 116, 232 },
	source = { 356, 250 },
	enchant = { 614, 176 },
	status = { 798, 74 },
}

local function lists()
	local data = SoT_WebData
	local t = type(data) == "table" and data.bisLists
	return type(t) == "table" and t or {}
end

local function classesOf()
	local out, seen = {}, {}
	for _, list in ipairs(lists()) do
		if type(list.class) == "string" and not seen[list.class] then
			seen[list.class] = true
			out[#out + 1] = list.class
		end
	end
	table.sort(out)
	return out
end

local function listsOf(class)
	local out = {}
	for _, list in ipairs(lists()) do
		if list.class == class then
			out[#out + 1] = list
		end
	end
	return out
end

-- Whether it's the list the website has this character on.
local function isMine(list)
	return Bis.ClassFile(list.class) == Bis.PlayerClass() and list.spec == Bis:MySpec()
end

function Window:Default()
	local first
	for _, list in ipairs(lists()) do
		if isMine(list) then
			return list
		end
		if not first and Bis.ClassFile(list.class) == Bis.PlayerClass() then
			first = list
		end
	end
	return first or lists()[1]
end

local function text(parent, font, column)
	local fs = parent:CreateFontString(nil, "OVERLAY", font)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	if column then
		fs:SetPoint("LEFT", COLUMNS[column][1], 0)
		fs:SetWidth(COLUMNS[column][2])
	end
	return fs
end

local function button(parent, width)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	return b
end

local function insertLink(itemID)
	local _, link = C_Item.GetItemInfo(itemID)
	if not link then
		return
	end
	if ChatFrameUtil and ChatFrameUtil.InsertLink then
		ChatFrameUtil.InsertLink(link)
	elseif ChatEdit_InsertLink then
		ChatEdit_InsertLink(link)
	end
end

local function showTooltip(row)
	local item = row.item
	if not item then
		return
	end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetItemByID(item.id)
	local function extra(label, value)
		if value then
			GameTooltip:AddLine(label .. value, 0.41, 0.8, 0.94, true)
		end
	end
	extra("From: ", row.from ~= "" and row.from or nil)
	extra("Token: ", item.token)
	extra("Enchant: ", item.enchant)
	extra("", item.note)
	GameTooltip:Show()
end

function Window:Row(i)
	local row = self.rows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, self.frame)
	row:SetSize(WIDTH - 2 * PAD, ROW_HEIGHT)
	row:SetPoint("TOPLEFT", PAD, -TOP - (i - 1) * ROW_HEIGHT)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.slot = text(row, "GameFontNormalSmall", "slot")
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(20, 20)
	row.icon:SetPoint("LEFT", 90, 0)
	row.name = text(row, "GameFontHighlight", "name")
	row.source = text(row, "GameFontHighlightSmall", "source")
	row.enchant = text(row, "GameFontDisableSmall", "enchant")
	row.status = text(row, "GameFontNormalSmall", "status")
	row:SetScript("OnEnter", showTooltip)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	row:SetScript("OnClick", function(self)
		if self.item and IsModifiedClick("CHATLINK") then
			insertLink(self.item.id)
		end
	end)
	self.rows[i] = row
	return row
end

local STATUS = {
	has = "|cff1eff00Have|r",
	token = "|cffff9919Token won|r",
	missing = "|cffffd100Need|r",
}

function Window:FillRow(row, item, mine)
	row.item = item
	row.from = item.source or ""
	if item.zone and item.zone ~= item.source then
		row.from = row.from .. (row.from ~= "" and " - " or "") .. item.zone
	end
	-- The client's own name and quality once it knows the item; asked for
	-- here, ITEM_DATA_LOAD_RESULT fills the window again.
	local name, _, quality = C_Item.GetItemInfo(item.id)
	if not name and not self.asked[item.id] then
		self.asked[item.id] = true
		pcall(C_Item.RequestLoadItemDataByID, item.id)
	end
	local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	row.slot:SetText(item.slot or "")
	row.icon:SetTexture(C_Item.GetItemIconByID(item.id) or UNKNOWN_ICON)
	row.name:SetText((color and color.hex or "|cffffffff") .. (name or item.name or ("item " .. item.id)) .. "|r")
	row.source:SetText(row.from)
	row.enchant:SetText(item.enchant or "")
	row.status:SetText(mine and STATUS[Bis:Mine(item.id)] or "")
	row:Show()
end

function Window:Select(list)
	self.list = list
	self:Refresh()
end

function Window:Refresh()
	local frame, list = self.frame, self.list
	if not frame then
		return
	end
	local mine = list and isMine(list)
	frame.empty:SetShown(not list)
	frame.header:SetText(list and string.format("%s%s - %s|r%s", Bis.ClassColor(list.class), list.class, list.spec,
		mine and "  |cff888888your list|r" or "") or "")

	for _, b in pairs(self.classButtons) do
		b:Hide()
	end
	local classes = classesOf()
	local width = math.floor((WIDTH - 2 * PAD) / math.max(#classes, 1))
	for i, class in ipairs(classes) do
		local b = self.classButtons[i]
		if not b then
			b = button(frame, width)
			b:SetScript("OnClick", function(self)
				Window:Select(listsOf(self.class)[1])
			end)
			self.classButtons[i] = b
		end
		b.class = class
		b:SetWidth(width - 2)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", PAD + (i - 1) * width, -30)
		b:SetText(Bis.ClassColor(class) .. class .. "|r")
		b:SetAlpha(list and list.class == class and 1 or 0.6)
		b:Show()
	end

	local own = list and listsOf(list.class) or {}
	for i = 1, math.max(LIST_BUTTONS, #own) do
		local b = self.listButtons[i]
		if own[i] and not b then
			b = button(frame, 124)
			b:SetPoint("TOPLEFT", PAD + (i - 1) * 126, -56)
			b:SetScript("OnClick", function(self)
				Window:Select(self.list)
			end)
			self.listButtons[i] = b
		end
		if b then
			b.list = own[i]
			b:SetShown(own[i] ~= nil)
			if own[i] then
				b:SetText(own[i].spec)
				b:SetAlpha(own[i] == list and 1 or 0.6)
			end
		end
	end

	local items = list and list.items or {}
	for i, item in ipairs(items) do
		self:FillRow(self:Row(i), item, mine)
	end
	for i = #items + 1, #self.rows do
		self.rows[i].item = nil
		self.rows[i]:Hide()
	end
	frame:SetHeight(TOP + math.max(#items, 3) * ROW_HEIGHT + 34)
end

function Window:Create()
	local frame = CreateFrame("Frame", "SoTBisFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(WIDTH, 560)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("HIGH")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()
	table.insert(UISpecialFrames, "SoTBisFrame") -- Esc closes it

	local title = frame.TitleText or (frame.TitleContainer and frame.TitleContainer.TitleText)
	if not title then
		title = text(frame, "GameFontHighlight")
		title:SetPoint("TOP", 0, -5)
	end
	title:SetText("Stalkers of Time - BiS")

	frame.header = text(frame, "GameFontNormalLarge")
	frame.header:SetPoint("TOPLEFT", PAD, -88)
	frame.empty = text(frame, "GameFontHighlight")
	frame.empty:SetPoint("TOPLEFT", PAD, -TOP)
	frame.empty:SetText("No lists yet: open SoT Companion, then /reload.")
	local hint = text(frame, "GameFontDisableSmall")
	hint:SetPoint("BOTTOMLEFT", PAD, 12)
	hint:SetText("Shift-click: link in chat. /sot bis on | off: the lists on item tooltips. Pick your list on the website, My page.")

	self.frame, self.rows, self.classButtons, self.listButtons, self.asked = frame, {}, {}, {}, {}

	-- Names and icons that arrive later: one refresh for all of them. Bags
	-- and gear change "Have".
	local pending = false
	frame:SetScript("OnEvent", function()
		if pending or not frame:IsShown() then
			return
		end
		pending = true
		C_Timer.After(0.2, function()
			pending = false
			if frame:IsShown() then
				Window:Refresh()
			end
		end)
	end)
	frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
	frame:RegisterEvent("BAG_UPDATE_DELAYED")
	frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
end

function Window:Show(list)
	if not self.frame then
		self:Create()
	end
	self:Select(list or self.list or self:Default())
	self.frame:Show()
end

function Window:Toggle()
	if self.frame and self.frame:IsShown() then
		self.frame:Hide()
	else
		self:Show()
	end
end

-- "" toggles it; "on" / "off": the tooltips; "warr": that class.
local function command(input)
	local word = (input or ""):lower():match("^%s*(.-)%s*$")
	if word == "on" or word == "off" then
		Bis:SetEnabled(word == "on")
		return
	end
	if word ~= "" then
		for _, class in ipairs(classesOf()) do
			if class:lower():find(word, 1, true) == 1 then
				Window:Show(listsOf(class)[1])
				return
			end
		end
	end
	Window:Toggle()
end

SoT.commands.bis = command
SLASH_SOTBIS1 = "/sotbis"
SLASH_SOTBIS2 = "/bis"
SlashCmdList.SOTBIS = command
