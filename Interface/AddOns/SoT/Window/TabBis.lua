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
-- Mine: the player's own list (Own.lua), a row a slot. Click a slot, then type
-- a name or ID, shift-click an item or drag it onto the window; "Copy to Mine"
-- on the other two starts it from that list.
--
-- A row: slot, item (hover: its tooltip, shift-click: link), where it comes
-- from, enchant (own list: is the slot enchanted), and on the character's own list whether it has the item.

local _, SoT = ...
local Bis = SoT.bis

local Window, Own = SoT.window, SoT.own

local Tab = { title = "BiS lists" }
Window.tabs.bis = Tab

local WIDTH = Window.WIDTH - 2 * Window.PAD
-- From the top: whose lists, the classes, the specs, the title, the rows.
local CLASSES, SPECS, TITLE, TOP = 28, 54, 84, 108
local ROW_HEIGHT = 22 -- 18 rows at most (Wowhead's)
local LIST_WIDTH = 136
-- Whose lists: SoT_WebData's key and the button's label.
local SOURCES = { { key = "bisLists", label = "Guild" }, { key = "wowheadLists", label = "Wowhead" },
	{ key = "mine", label = "Mine" } }
local RESULTS = 8
Tab.source = "bisLists"
local LIST_BUTTONS = 6
-- x and width of the columns
local COLUMNS = {
	slot = { 0, 86 },
	name = { 116, 232 },
	source = { 356, 250 },
	enchant = { 614, 150 },
	status = { 770, 100 },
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

-- The item on the cursor into the own list; true when there was one.
function Tab:Receive(key)
	if self.source ~= "mine" then
		return false
	end
	local kind, id = GetCursorInfo()
	if kind ~= "item" then
		return false
	end
	ClearCursor()
	self:AddItem(id, key)
	return true
end

function Tab:AddItem(id, key)
	local added, why = Own:Add(id, key or self.slot)
	if not added then
		SoT.Print(why)
		return
	end
	self.slot = nil
	self.input:SetText("")
	self:Refresh()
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
	row.picked = row:CreateTexture(nil, "BACKGROUND")
	row.picked:SetAllPoints()
	row.picked:SetColorTexture(1, 0.82, 0, 0.12)
	row.remove = Window.Button(row, 22, "x", function()
		Own:Set(row.key)
		Tab:Refresh()
	end)
	row.remove:SetPoint("RIGHT", 0, 0)
	row.onPick = function(self)
		if Tab.source == "mine" and not Tab:Receive(self.key) then
			Tab.slot = Tab.slot ~= self.key and self.key or nil
			Tab.input:SetFocus()
			Tab:Refresh()
		end
	end
	row:SetScript("OnReceiveDrag", function(self)
		Tab:Receive(self.key)
	end)
	self.rows[i] = row
	return row
end

local STATUS = {
	token = "|cffff9919Token won|r",
	missing = "|cffffd100Need|r",
}

local function statusText(status, itemID)
	return status == "has" and Window.HasText(itemID) or STATUS[status] or ""
end

function Tab:FillRow(row, item, mine)
	Window.FillItem(row, item)
	row.slot:SetText(item.slot or "")
	row.source:SetText(Window.From(item))
	local mark = mine and Window.EnchantMark(item) or ""
	row.enchant:SetText(mark .. (mark ~= "" and " " or "") .. (item.enchant or ""))
	row.status:SetText(mine and statusText(Bis:Status(item.id), item.id) or "")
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
	self.copyAsked, self.slot = nil, nil
	if source == "mine" then
		self.source = source -- self.list stays, for going back
		self:Refresh()
		return
	end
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

-- This character's list: the guild's (off: for its off-spec), or (mine) the
-- player's own.
function Tab:OpenOwn(mine, off)
	self.source, self.list, self.copyAsked = mine and "mine" or "bisLists", off and Bis:MyList(true) or nil, nil
	Window:Select("bis")
end

function Tab:RefreshResults()
	local text = self.input:GetText() or ""
	local found = self.source == "mine" and Own:Search(text, RESULTS, self.slot) or {}
	for i, row in ipairs(self.results) do
		if found[i] then
			Window.FillItem(row, found[i])
		else
			row.item = nil
			row:Hide()
		end
	end
	local id = self.source == "mine" and #found == 0 and text:match("^%s*(%d+)%s*$")
	self.noResult:SetText(id and Own.Unknown(id) or "")
	self.resultBox:SetHeight(math.max(#found, 1) * ROW_HEIGHT + 8)
	self.resultBox:SetShown(#found > 0 or id and true or false)
end

function Tab:RefreshMine()
	local slots, filled = Own:Slots()
	local have = 0
	for i, item in ipairs(slots) do
		local row = self:Row(i)
		row.key = item.key
		if item.id then
			self:FillRow(row, item, true)
			row.status:SetText(item.status == "token" and "|cffff9919Token|r" or statusText(item.status, item.id))
			have = have + (item.status == "has" and 1 or 0)
		else
			row.item = nil
			row.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
			row.slot:SetText(item.slot)
			row.name:SetText("|cff666666Empty|r")
			row.source:SetText("")
			row.enchant:SetText("")
			row.status:SetText("")
			row:Show()
		end
		row.remove:SetShown(item.id ~= nil)
		row.picked:SetShown(self.slot == item.key)
	end
	for i = #slots + 1, #self.rows do
		self.rows[i].item = nil
		self.rows[i]:Hide()
	end
	self.header:SetText("My own list" .. (filled > 0 and string.format("  |cff888888%d of %d|r", have, filled) or ""))
	self:RefreshResults()
end

function Tab:Refresh()
	local isOwn = self.source == "mine"
	self.entry:SetShown(isOwn)
	if isOwn then
		for _, b in ipairs(self.sourceButtons) do
			b:SetAlpha(b.source == self.source and 1 or 0.6)
		end
		for _, buttons in ipairs({ self.classButtons, self.listButtons }) do
			for _, b in pairs(buttons) do
				b:Hide()
			end
		end
		self.empty:Hide()
		self.copy:Hide()
		self.off:Hide()
		self:RefreshMine()
		return
	end
	self.resultBox:Hide()
	self.list = self.list or self:Default()
	local list = self.list
	self.copy:SetShown(list ~= nil and Bis.ClassFile(list.class) == Bis.PlayerClass())
	-- The off-spec: a guild list of the class that isn't the one it follows.
	local isOff = list ~= nil and list.spec == Bis:OffSpec()
	self.off:SetShown(self.source == "bisLists" and self.copy:IsShown() and list.spec ~= Bis:MySpec())
	self.off:SetText(isOff and "Not my off-spec" or "Set as off-spec")
	self.copy:SetText(self.copyAsked == list and list and "Replace mine?" or "Copy to Mine")
	local mine = list and isMine(list)
	-- Every guild list of the class (a second spec's) says what the character has.
	local own = list and self.source == "bisLists" and Bis.ClassFile(list.class) == Bis.PlayerClass()
	local have = 0
	for _, item in ipairs(own and list.items or {}) do
		have = have + (Bis:Status(item.id) == "has" and 1 or 0)
	end
	self.empty:SetShown(not list)
	self.empty:SetText((self.source == "wowheadLists" and "No Wowhead lists from the website yet" or "No lists yet")
		.. ": open SoT Companion, then /reload.")
	for _, b in ipairs(self.sourceButtons) do
		b:SetAlpha(b.source == self.source and 1 or 0.6)
	end
	self.header:SetText(list and string.format("%s%s%s%s - %s|r%s", Bis.ClassIcon(list.class, 20),
		Bis.SpecIcon(list.class, list.spec, 20), Bis.ClassColor(list.class), list.class, list.spec,
		own and string.format("  |cff888888%d of %d%s|r", have, #list.items, mine and ", your list" or own and list.spec == Bis:OffSpec() and ", your off-spec" or "") or "") or "")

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
		b:SetPoint("TOPLEFT", (i - 1) * width, -CLASSES)
		b:SetText(Bis.ClassIcon(class, 14) .. Bis.ClassColor(class) .. class .. "|r")
		b:SetAlpha(list and list.class == class and 1 or 0.6)
		b:Show()
	end

	local specs = list and listsOf(list.class) or {}
	for i = 1, math.max(LIST_BUTTONS, #specs) do
		local b = self.listButtons[i]
		if specs[i] and not b then
			b = Window.Button(self.panel, LIST_WIDTH)
			b:SetPoint("TOPLEFT", (i - 1) * (LIST_WIDTH + 2), -SPECS)
			b:SetScript("OnClick", function(self)
				Tab:Select(self.list)
			end)
			self.listButtons[i] = b
		end
		if b then
			b.list = specs[i]
			b:SetShown(specs[i] ~= nil)
			if specs[i] then
				b:SetText(Bis.SpecIcon(specs[i].class, specs[i].spec, 14) .. specs[i].spec)
				b:SetAlpha(specs[i] == list and 1 or 0.6)
			end
		end
	end

	local items = list and list.items or {}
	for i, item in ipairs(items) do
		local row = self:Row(i)
		self:FillRow(row, item, own)
		row.remove:Hide()
		row.picked:Hide()
	end
	for i = #items + 1, #self.rows do
		self.rows[i].item = nil
		self.rows[i]:Hide()
	end
end

-- Mine: the search box, what it found, and how to add an item.
function Tab:CreateEntry(panel)
	local entry = CreateFrame("Frame", nil, panel)
	entry:SetPoint("TOPLEFT", 0, -CLASSES)
	entry:SetSize(WIDTH, 48)
	self.entry = entry
	local input = CreateFrame("EditBox", nil, entry, "InputBoxTemplate")
	input:SetSize(300, 22)
	input:SetPoint("TOPLEFT", 6, 0)
	input:SetAutoFocus(false)
	input:SetScript("OnTextChanged", function()
		Tab:RefreshResults()
	end)
	input:SetScript("OnEscapePressed", function(self)
		self:SetText("")
		self:ClearFocus()
	end)
	input:SetScript("OnEnterPressed", function()
		local first = Tab.results[1].item
		if first then
			Tab:AddItem(first.id)
		end -- else the box says why
	end)
	input:SetScript("OnReceiveDrag", function()
		Tab:Receive()
	end)
	input:SetScript("OnMouseDown", function()
		Tab:Receive()
	end)
	self.input = input
	local hint = Window.Text(entry, "GameFontDisableSmall", WIDTH)
	hint:SetPoint("TOPLEFT", 0, -26)
	hint:SetWordWrap(true)
	hint:SetText("Type a name or item ID, shift-click an item into the box or drag it here. Click a slot first to choose which one. "
		.. "Names find items on the Guild and Wowhead lists.")

	local box = CreateFrame("Frame", nil, entry)
	box:SetPoint("TOPLEFT", 0, -24)
	box:SetSize(420, 8)
	box:SetFrameStrata("DIALOG")
	box:EnableMouse(true)
	local back = box:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0.05, 0.05, 0.05, 0.97)
	self.resultBox, self.results = box, {}
	self.noResult = Window.Text(box, "GameFontHighlightSmall", 404)
	self.noResult:SetPoint("TOPLEFT", 8, -10)
	for i = 1, RESULTS do
		local row = Window.ItemRow(box, 412, ROW_HEIGHT, 4)
		row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_HEIGHT)
		row.name = Window.Text(row, "GameFontHighlight", 370)
		row.name:SetPoint("LEFT", 30, 0)
		row.onPick = function(self)
			Tab:AddItem(self.item.id)
		end
		self.results[i] = row
	end

	-- A link shift-clicked while the box has the cursor (as AceGUI's EditBox).
	local function onLink(link)
		local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
		if id and Tab.source == "mine" and input:IsVisible() and input:HasFocus() then
			Tab:AddItem(id)
		end
	end
	if ChatFrameUtil and ChatFrameUtil.InsertLink then
		hooksecurefunc(ChatFrameUtil, "InsertLink", onLink)
	elseif ChatEdit_InsertLink then
		hooksecurefunc("ChatEdit_InsertLink", onLink)
	end
end

function Tab:Create(panel)
	self.rows, self.classButtons, self.listButtons = {}, {}, {}
	self.header = Window.Text(panel, "GameFontNormalLarge")
	self.header:SetPoint("TOPLEFT", 0, -TITLE)
	self.sourceButtons = {}
	for i, source in ipairs(SOURCES) do
		local b = Window.Button(panel, 90, source.label, function()
			Tab:SetSource(source.key)
		end)
		b:SetPoint("TOPLEFT", (i - 1) * 92, 0)
		b.source = source.key
		self.sourceButtons[i] = b
	end
	-- A second click when there is a list to lose.
	self.copy = Window.Button(panel, 110, "Copy to Mine", function()
		local _, filled = Own:Slots()
		if filled > 0 and Tab.copyAsked ~= Tab.list then
			Tab.copyAsked = Tab.list
			Tab:Refresh()
			return
		end
		if Own:Copy(Tab.list) then
			Tab:SetSource("mine")
		else
			SoT.Print("The website's data is too old for this: open SoT Companion, then /reload.")
		end
	end)
	self.copy:SetPoint("TOPRIGHT", 0, 0)
	self.off = Window.Button(panel, 130, "Set as off-spec", function()
		Bis:PickOff(Tab.list.spec ~= Bis:OffSpec() and Tab.list.spec or nil)
		Tab:Refresh()
	end)
	self.off:SetPoint("TOPRIGHT", -114, 0)
	self:CreateEntry(panel)
	self.empty = Window.Text(panel)
	self.empty:SetPoint("TOPLEFT", 0, -TOP)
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
		if Tab.source == "mine" then
			Tab.source = "bisLists"
		end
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
