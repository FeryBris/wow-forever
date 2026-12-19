-- The guild's BiS lists: the SoT window's BiS tab. /sotbis, /sot bis, /bis
-- (other BiS addons use /bis too; the game gives it to one of them).
--
-- SoT_WebData.bisLists = { { class = "Warrior", spec = "Fury", items = { { id,
-- slot, name, source, zone, token, enchant, note } } } } - from the website,
-- in the sheet's order. Opens on this character's own list (myBis), else its
-- class's first.
--
-- Guild | Wowhead: SoT_WebData.wowheadLists has the Wowhead guides' lists, to
-- look at only: { id, slot, name, source, rank, alts = { { id, name, source,
-- rank } } } - the slot's top pick, hover for the next ones. Tooltips, My
-- character and the council's Wants stay with the guild's lists.
--
-- A row: slot, item (hover: its tooltip, shift-click: link), where it comes
-- from, enchant (own list: is the slot enchanted), and on the character's own list whether it has the item.

local _, SoT = ...
local Bis = SoT.bis

local Window = SoT.window

local Tab = { title = "BiS lists" }
Window.tabs.bis = Tab

local WIDTH = Window.WIDTH - 2 * Window.PAD
local ROW_HEIGHT, TOP = 23, 82 -- 18 rows at most (Wowhead's)
local LIST_WIDTH = 136
-- Whose lists: SoT_WebData's key and the button's label.
local SOURCES = { { key = "bisLists", label = "Guild" }, { key = "wowheadLists", label = "Wowhead" } }
Tab.source = "bisLists"
local LIST_BUTTONS = 6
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
	local t = type(data) == "table" and data[Tab.source]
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
	return Tab.source == "bisLists" and Bis.ClassFile(list.class) == Bis.PlayerClass() and list.spec == Bis:MySpec()
end

function Tab:Default()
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

local function cell(row, font, column)
	local fs = Window.Text(row, font, COLUMNS[column][2])
	fs:SetPoint("LEFT", COLUMNS[column][1], 0)
	return fs
end

function Tab:Row(i)
	local row = self.rows[i]
	if row then
		return row
	end
	row = Window.ItemRow(self.panel, WIDTH, ROW_HEIGHT, 90)
	row:SetPoint("TOPLEFT", 0, -TOP - (i - 1) * ROW_HEIGHT)
	row.slot = cell(row, "GameFontNormalSmall", "slot")
	row.name = cell(row, "GameFontHighlight", "name")
	row.source = cell(row, "GameFontHighlightSmall", "source")
	row.enchant = cell(row, "GameFontDisableSmall", "enchant")
	row.status = cell(row, "GameFontNormalSmall", "status")
	self.rows[i] = row
	return row
end

local STATUS = {
	has = Window.CHECK,
	token = "|cffff9919Token won|r",
	missing = "|cffffd100Need|r",
}

function Tab:FillRow(row, item, mine)
	Window.FillItem(row, item)
	row.slot:SetText(item.slot or "")
	row.source:SetText(Window.From(item))
	local mark = mine and Window.EnchantMark(item) or ""
	row.enchant:SetText(mark .. (mark ~= "" and " " or "") .. (item.enchant or ""))
	row.status:SetText(mine and STATUS[Bis:Mine(item.id)] or "")
	if self.source == "wowheadLists" then
		row.enchant:SetText(item.rank or "")
		row.status:SetText(type(item.alts) == "table" and "|cff888888+" .. #item.alts .. " more|r" or "")
	end
end

function Tab:Select(list)
	self.list = list
	self:Refresh()
end

-- The other source's list for the same spec, else the same talent tree, else
-- the class's first.
function Tab:SetSource(source)
	local was = self.list
	self.source, self.list = source, nil
	local tree, first
	for _, list in ipairs(was and listsOf(was.class) or {}) do
		if list.spec == was.spec then
			self.list = list
			break
		end
		tree = tree or (list.tree and list.tree == was.tree and list)
		first = first or list
	end
	self.list = self.list or tree or first
	self:Refresh()
end

-- The guild's list this character is on.
function Tab:OpenOwn()
	self.source, self.list = "bisLists", nil
	Window:Select("bis")
end

function Tab:Refresh()
	self.list = self.list or self:Default()
	local list = self.list
	local mine = list and isMine(list)
	self.empty:SetShown(not list)
	for _, b in ipairs(self.sourceButtons) do
		b:SetAlpha(b.source == self.source and 1 or 0.6)
	end
	self.header:SetText(list and string.format("%s%s%s%s - %s|r%s", Bis.ClassIcon(list.class, 20),
		Bis.SpecIcon(list.class, list.spec, 20), Bis.ClassColor(list.class), list.class, list.spec,
		mine and "  |cff888888your list|r" or "") or "")

	for _, b in pairs(self.classButtons) do
		b:Hide()
	end
	local classes = classesOf()
	local width = math.floor(WIDTH / math.max(#classes, 1))
	for i, class in ipairs(classes) do
		local b = self.classButtons[i]
		if not b then
			b = Window.Button(self.panel, width)
			b:SetScript("OnClick", function(self)
				Tab:Select(listsOf(self.class)[1])
			end)
			self.classButtons[i] = b
		end
		b.class = class
		b:SetWidth(width - 2)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", (i - 1) * width, 0)
		b:SetText(Bis.ClassIcon(class, 14) .. Bis.ClassColor(class) .. class .. "|r")
		b:SetAlpha(list and list.class == class and 1 or 0.6)
		b:Show()
	end

	local own = list and listsOf(list.class) or {}
	for i = 1, math.max(LIST_BUTTONS, #own) do
		local b = self.listButtons[i]
		if own[i] and not b then
			b = Window.Button(self.panel, LIST_WIDTH)
			b:SetPoint("TOPLEFT", (i - 1) * (LIST_WIDTH + 2), -26)
			b:SetScript("OnClick", function(self)
				Tab:Select(self.list)
			end)
			self.listButtons[i] = b
		end
		if b then
			b.list = own[i]
			b:SetShown(own[i] ~= nil)
			if own[i] then
				b:SetText(Bis.SpecIcon(own[i].class, own[i].spec, 14) .. own[i].spec)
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
end

function Tab:Create(panel)
	self.rows, self.classButtons, self.listButtons = {}, {}, {}
	self.header = Window.Text(panel, "GameFontNormalLarge")
	self.header:SetPoint("TOPLEFT", 0, -56)
	self.sourceButtons = {}
	for i, source in ipairs(SOURCES) do
		local b = Window.Button(panel, 90, source.label, function()
			Tab:SetSource(source.key)
		end)
		b:SetPoint("TOPRIGHT", (i - #SOURCES) * 92, -52)
		b.source = source.key
		self.sourceButtons[i] = b
	end
	self.empty = Window.Text(panel)
	self.empty:SetPoint("TOPLEFT", 0, -TOP)
	self.empty:SetText("No lists yet: open SoT Companion, then /reload.")
end

-- "" toggles the window on this tab; "on" / "off": the tooltips; "warr":
-- that class.
local function command(input)
	local word = (input or ""):lower():match("^%s*(.-)%s*$")
	if word == "on" or word == "off" then
		Bis:SetEnabled(word == "on")
		return
	end
	if word ~= "" then
		for _, class in ipairs(classesOf()) do
			if class:lower():find(word, 1, true) == 1 then
				Tab.list = listsOf(class)[1]
				Window:Show("bis")
				return
			end
		end
	end
	Window:Toggle("bis")
end

SoT.commands.bis = command
SLASH_SOTBIS1 = "/sotbis"
SLASH_SOTBIS2 = "/bis"
SlashCmdList.SOTBIS = command
