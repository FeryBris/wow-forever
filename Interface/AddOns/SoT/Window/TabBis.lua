-- The guild's BiS lists: the SoT window's BiS tab. /sotbis, /sot bis, /bis
-- (other BiS addons use /bis too; the game gives it to one of them).
--
-- SoT_WebData.bisLists = { { class = "Warrior", spec = "Fury", items = { { id,
-- slot, name, source, zone, token, enchant, note } } } } - from the website,
-- in the sheet's order. Opens on this character's own list (myBis), else its
-- class's first.
--
-- Sub-tabs: Guild, other people's lists (the Wowhead guides, foreverbis.net,
-- wowforever.be), Mine. SoT_WebData.guideLists has theirs, to look at only:
-- { source, phase (0: pre-raid), class, spec, tree, items = { { id, slot, key,
-- rank, alts = { { id, rank } } } } } - the slot's top pick, the next ones as
-- icons on the right; guideItems[id] = { name, source }. The button on the
-- right picks the phase. Tooltips, My character and the council's Wants stay
-- with the guild's lists.
--
-- Mine: the lists the player made (Own.lua), a button each where the classes
-- are, a row a slot. Click a slot, then type a name or ID, shift-click an item
-- or drag it onto the window; "Copy to Mine" on the other two makes a new one
-- from that list. Top right: Duplicate, Rename, Delete.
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
-- Whose lists; `guide`: other people's (SoT_WebData.guideLists' source).
local SOURCES = { { key = "bisLists", label = "Guild" }, { key = "wowhead", label = "Wowhead", guide = true },
	{ key = "foreverbis", label = "ForeverBiS.net", guide = true }, { key = "wowforever", label = "wowforever.be", guide = true },
	{ key = "mine", label = "Mine" } }
local GUIDES = {}
for _, source in ipairs(SOURCES) do
	GUIDES[source.key] = source.guide and source.label or nil
end
local RESULTS = 8
local ARROW = " |TInterface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up:16:16:0:0:32:32:6:26:6:26|t"
Tab.source = "bisLists"
local LIST_BUTTONS = 6
-- x and width of the columns
local COLUMNS = {
	slot = { 0, 86 },
	name = { 116, 232 },
	source = { 356, 250 },
	enchant = { 614, 308 },
	status = { 930, 100 },
}
-- The guides: the slot's next items as icons (ranks are in the tooltips); with more than
-- ALTS of them the last place says how many (the row's tooltip names them all).
local ALTS_X, ALT_SIZE, ALTS = 614, 20, 21

-- A guide's lists, their items with name and source; put together when first
-- looked at (SoT_WebData only changes at /reload).
local guides, guidesOf = {}, nil
local function guideLists(source)
	local data = SoT_WebData
	if guidesOf ~= data.guideLists then
		guides, guidesOf = {}, data.guideLists
	end
	if guides[source] then
		return guides[source]
	end
	local known, out = type(data.guideItems) == "table" and data.guideItems or {}, {}
	local function tell(item)
		local info = known[item.id] or {}
		item.name, item.source = info.name, info.source
	end
	for _, list in ipairs(type(data.guideLists) == "table" and data.guideLists or {}) do
		if list.source == source then
			for _, item in ipairs(list.items or {}) do
				tell(item)
				for _, alt in ipairs(type(item.alts) == "table" and item.alts or {}) do
					tell(alt)
				end
			end
			out[#out + 1] = list
		end
	end
	guides[source] = out
	return out
end

local function lists()
	local data = SoT_WebData
	if type(data) ~= "table" then
		return {}
	end
	if GUIDES[Tab.source] then
		return guideLists(Tab.source)
	end
	local t = data[Tab.source]
	return type(t) == "table" and t or {}
end

local function phaseLabel(phase)
	return phase == 0 and "Pre-raid" or "Phase " .. phase
end

-- The phases a guide has a list of this spec for, the newest first.
local function phasesOf(list)
	local out = {}
	for _, other in ipairs(list and GUIDES[Tab.source] and lists() or {}) do
		if other.class == list.class and other.spec == list.spec then
			out[#out + 1] = other.phase or 0
		end
	end
	table.sort(out, function(a, b)
		return a > b
	end)
	return out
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

-- One list a spec: the phase picked (SoTDB.bisPhase), else the newest it has.
local function listsOf(class)
	local out, at = {}, {}
	for _, list in ipairs(lists()) do
		if list.class == class then
			local i = at[list.spec]
			if not i then
				out[#out + 1] = list
				at[list.spec] = #out
			elseif out[i].phase ~= SoTDB.bisPhase and (list.phase == SoTDB.bisPhase or (list.phase or 0) > (out[i].phase or 0)) then
				out[i] = list
			end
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
	first = first or lists()[1]
	return first and listsOf(first.class)[1]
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

-- The own list that is open: the one picked, else the first; nil: none yet.
function Tab:OwnList()
	return Own:Get(self.ownId) or Own:Lists()[1]
end

function Tab:AddItem(id, key)
	local list = self:OwnList()
	local added, uid = Own:Add(list and list.uid, id, key or self.slot)
	if not added then
		SoT.Print(uid) -- why not
		return
	end
	self.ownId = uid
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
	row.alts = {}
	row.moreAlts = Window.Text(row, "GameFontDisableSmall")
	row.moreAlts:SetPoint("LEFT", ALTS_X + (ALTS - 1) * ALT_SIZE + 2, 0)
	row.picked = row:CreateTexture(nil, "BACKGROUND")
	row.picked:SetAllPoints()
	row.picked:SetColorTexture(1, 0.82, 0, 0.12)
	row.remove = Window.Button(row, 22, "x", function()
		Own:Set(Tab:OwnList().uid, row.key)
		Tab:Refresh()
	end)
	row.remove:SetPoint("RIGHT", 0, 0)
	row.onPick = function(self)
		if Tab.source == "mine" and not Tab:Receive(self.key) then
			Tab.slot = Tab.slot ~= self.key and self.key or nil
			Tab.input:SetFocus()
			Tab:Refresh()
		elseif Tab.source ~= "mine" and self.item and self.item.id then
			SoT.details:Toggle(self.item)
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

function Tab:FillAlts(row, alts)
	alts = type(alts) == "table" and alts or {}
	local count = #alts > ALTS and ALTS - 1 or #alts
	for i = 1, math.max(count, #row.alts) do
		local icon = row.alts[i]
		if not icon then
			icon = Window.ItemRow(row, ALT_SIZE, ROW_HEIGHT, 1)
			icon:SetPoint("LEFT", ALTS_X + (i - 1) * ALT_SIZE, 0)
			row.alts[i] = icon
		end
		if i <= count then
			Window.FillItem(icon, alts[i])
		else
			icon.item = nil
			icon:Hide()
		end
	end
	row.moreAlts:SetText(#alts > count and "+" .. #alts - count or "")
end

function Tab:FillRow(row, item, mine)
	Window.FillItem(row, item)
	row.slot:SetText(item.slot or "")
	row.source:SetText(Window.From(item))
	row.marksEnchant = mine
	row.noDetails = self.source == "mine" -- a click picks the slot
	local mark = mine and Window.EnchantMark(item) or ""
	row.enchant:SetText(mark .. (mark ~= "" and " " or "") .. (item.enchant or ""))
	row.status:SetText(mine and statusText(Bis:Status(item.id), item.id) or "")
	local guide = GUIDES[self.source] ~= nil
	if guide then
		row.enchant:SetText("") -- the icons' place
	end
	self:FillAlts(row, guide and item.alts)
end

-- The same spec's list of that phase, kept for the other specs and sources.
-- The newest one isn't kept: the next phase then opens by itself.
function Tab:SetPhase(phase)
	SoTDB.bisPhase = phase ~= phasesOf(self.list)[1] and phase or nil
	for _, list in ipairs(self.list and listsOf(self.list.class) or {}) do
		if list.spec == self.list.spec then
			self.list = list
			break
		end
	end
	self:Refresh()
end

-- The phase button's list.
function Tab:PhaseMenu(button)
	if not (MenuUtil and MenuUtil.CreateContextMenu) then
		return
	end
	MenuUtil.CreateContextMenu(button, function(_, root)
		for _, phase in ipairs(phasesOf(Tab.list)) do
			root:CreateRadio(phaseLabel(phase), function()
				return (Tab.list.phase or 0) == phase
			end, function()
				Tab:SetPhase(phase)
			end)
		end
	end)
end

function Tab:Select(list)
	self.list = list
	self:Refresh()
end

-- The other source's list for the same spec, else the same talent tree, else
-- the class's first.
function Tab:SetSource(source)
	self.deleteAsked, self.renaming, self.slot = nil, nil, nil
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

-- This character's list: the guild's, or (its uid) one the player made.
function Tab:OpenOwn(uid)
	self.source, self.list, self.ownId = uid and "mine" or "bisLists", nil, uid or self.ownId
	self.deleteAsked, self.renaming = nil, nil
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

-- The own lists' buttons, and the one for a new list.
function Tab:RefreshOwnButtons(lists, open)
	local count = #lists + (#lists < Own.MAX and 1 or 0)
	local width = math.min(130, math.floor(WIDTH / count))
	for i = 1, math.max(count, #self.ownButtons) do
		local b = self.ownButtons[i]
		if not b then
			b = Window.Button(self.panel, width)
			b:SetScript("OnClick", function(self)
				if self.uid then
					Tab:PickOwn(self.uid)
				else
					Tab:NewOwn()
				end
			end)
			self.ownButtons[i] = b
		end
		local list = lists[i]
		b.uid = list and list.uid
		b:SetWidth(width - 2)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", (i - 1) * width, -CLASSES)
		b:SetText(list and Own.Short(list.name, math.floor(width / 9)) or "+ New list")
		b:SetAlpha(list and open and list.uid == open.uid and 1 or 0.6)
		b:SetShown(i <= count)
	end
end

function Tab:PickOwn(uid)
	self.ownId, self.deleteAsked, self.renaming, self.slot = uid, nil, nil, nil
	self:Refresh()
end

-- The new list's name is asked for right away.
function Tab:NewOwn()
	local uid, why = Own:Create("New list")
	if not uid then
		SoT.Print(why)
		return
	end
	self:PickOwn(uid)
	self:StartRename()
end

function Tab:StartRename()
	local list = self:OwnList()
	self.renaming, self.deleteAsked = list and list.uid, nil
	self:Refresh()
	if list then
		self.nameBox:SetText(list.name)
		self.nameBox:SetFocus()
		self.nameBox:HighlightText()
	end
end

function Tab:EndRename(save)
	local uid = self.renaming
	self.renaming = nil
	self.nameBox:ClearFocus()
	if uid and save and self.nameBox:GetText():find("%S") then
		Own:Rename(uid, self.nameBox:GetText())
	end
	self:Refresh()
end

function Tab:RefreshMine()
	local lists, open = Own:Lists(), self:OwnList()
	self:RefreshOwnButtons(lists, open)
	for _, b in ipairs(self.ownTools) do
		b:SetShown(open ~= nil)
	end
	self.delete:SetText(open and self.deleteAsked == open.uid and "Really delete?" or "Delete")
	local naming = open ~= nil and self.renaming == open.uid
	self.nameBox:SetShown(naming)
	self.nameHint:SetShown(naming)
	self.header:SetShown(not naming)
	local slots, filled = Own:Slots(open and open.uid)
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
			Window.MarkHave(row)
			row.slot:SetText(item.slot)
			row.name:SetText("|cff666666Empty|r")
			row.source:SetText("")
			row.enchant:SetText("")
			row.status:SetText("")
			self:FillAlts(row)
			row:Show()
		end
		row.remove:SetShown(item.id ~= nil)
		row.picked:SetShown(self.slot == item.key)
	end
	for i = #slots + 1, #self.rows do
		self.rows[i].item = nil
		self.rows[i]:Hide()
	end
	self.header:SetText((open and open.name or "No list of your own yet: add an item, or copy one") .. (filled > 0 and string.format("  |cff888888%d of %d|r", have, filled) or ""))
	self:RefreshResults()
end

function Tab:Refresh()
	local isOwn = self.source == "mine"
	self.entry:SetShown(isOwn)
	if isOwn then
		for _, b in ipairs(self.sourceButtons) do
			b:SetActive(b.source == self.source)
		end
		for _, buttons in ipairs({ self.classButtons, self.listButtons }) do
			for _, b in pairs(buttons) do
				b:Hide()
			end
		end
		self.empty:Hide()
		self.copy:Hide()
		self.phase:Hide()
		self:RefreshMine()
		return
	end
	for _, widgets in ipairs({ self.ownButtons, self.ownTools, { self.nameBox, self.nameHint } }) do
		for _, w in ipairs(widgets) do
			w:Hide()
		end
	end
	self.header:Show()
	self.resultBox:Hide()
	self.list = self.list or self:Default()
	local list = self.list
	self.copy:SetShown(list ~= nil and Bis.ClassFile(list.class) == Bis.PlayerClass())
	self.phase:SetShown(list ~= nil and GUIDES[self.source] ~= nil)
	self.phase:SetText(list and phaseLabel(list.phase or 0) .. ARROW or "")
	local mine = list and isMine(list)
	-- Every guild list of the class (a second spec's) says what the character has.
	local own = list and self.source == "bisLists" and Bis.ClassFile(list.class) == Bis.PlayerClass()
	local have = 0
	for _, item in ipairs(own and list.items or {}) do
		have = have + (Bis:Status(item.id) == "has" and 1 or 0)
	end
	self.empty:SetShown(not list)
	self.empty:SetText((GUIDES[self.source] and "No " .. GUIDES[self.source] .. " lists from the website yet" or "No lists yet")
		.. ": open SoT Companion, then /reload.")
	for _, b in ipairs(self.sourceButtons) do
		b:SetActive(b.source == self.source)
	end
	self.header:SetText(list and string.format("%s%s%s%s - %s|r%s", Bis.ClassIcon(list.class, 20),
		Bis.SpecIcon(list.class, list.spec, 20), Bis.ClassColor(list.class), list.class, list.spec,
		own and string.format("  |cff888888%d of %d%s|r", have, #list.items, mine and ", your list" or "") or "") or "")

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
	entry:SetPoint("TOPLEFT", 0, -SPECS)
	entry:SetSize(WIDTH, 26)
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
	local hint = Window.Text(entry, "GameFontDisableSmall", WIDTH - 320)
	hint:SetPoint("TOPLEFT", 320, 2)
	hint:SetWordWrap(true)
	hint:SetText("Type a name or item ID, shift-click an item into the box or drag it here. Click a slot first to choose which one. "
		.. "Names find what is on the other lists.")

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
		row.noDetails = true -- a click adds it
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

-- Mine: what to do with the open list, and the box for its name.
function Tab:CreateOwnTools(panel)
	-- A second click: nothing brings the list back.
	self.delete = Window.Button(panel, 110, "Delete", function()
		local list = Tab:OwnList()
		if Tab.deleteAsked ~= list.uid then
			Tab.deleteAsked = list.uid
			Tab:Refresh()
			return
		end
		Own:Delete(list.uid)
		Tab:PickOwn(nil)
	end)
	self.delete:SetPoint("TOPRIGHT", 0, 3)
	self.rename = Window.Button(panel, 90, "Rename", function()
		if Tab.renaming then
			Tab:EndRename(true)
		else
			Tab:StartRename()
		end
	end)
	self.rename:SetPoint("TOPRIGHT", -114, 3)
	self.duplicate = Window.Button(panel, 90, "Duplicate", function()
		local uid, why = Own:Duplicate(Tab:OwnList().uid)
		if not uid then
			SoT.Print(why)
			return
		end
		Tab:PickOwn(uid)
	end)
	self.duplicate:SetPoint("TOPRIGHT", -208, 3)
	self.ownTools = { self.delete, self.rename, self.duplicate }

	local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
	box:SetSize(240, 22)
	box:SetPoint("TOPLEFT", 6, -TITLE + 3)
	box:SetAutoFocus(false)
	box:SetMaxLetters(Own.NAME_LENGTH)
	box:SetScript("OnEnterPressed", function()
		Tab:EndRename(true)
	end)
	box:SetScript("OnEscapePressed", function()
		Tab:EndRename(false)
	end)
	box:Hide()
	self.nameBox = box
	self.nameHint = Window.Text(panel, "GameFontDisableSmall")
	self.nameHint:SetPoint("TOPLEFT", 256, -TITLE - 2)
	self.nameHint:SetText("The list's name: Enter saves it, Esc leaves it.")
	self.nameHint:Hide()
end

function Tab:Create(panel)
	self.rows, self.classButtons, self.listButtons, self.ownButtons = {}, {}, {}, {}
	self.header = Window.Text(panel, "GameFontNormalLarge")
	self.header:SetPoint("TOPLEFT", 0, -TITLE)
	self.sourceButtons = {}
	for i, source in ipairs(SOURCES) do
		local b = Window.SubTab(panel, 110, source.label, function()
			Tab:SetSource(source.key)
		end)
		b:SetPoint("TOPLEFT", (i - 1) * 112, 0)
		b.source = source.key
		self.sourceButtons[i] = b
	end
	Window.SubRule(panel)
	self.copy = Window.Button(panel, 110, "Copy to Mine", function()
		local guide = GUIDES[Tab.source]
		local uid, why = Own:Copy(Tab.list, Tab.list.spec .. (guide and ((Tab.list.phase or 0) == 0 and " Pre-raid" or "")
			.. " (" .. guide .. ")" or ""))
		if not uid then
			SoT.Print(why)
			return
		end
		Tab:SetSource("mine")
		Tab:PickOwn(uid)
	end)
	self.copy:SetPoint("TOPRIGHT", 0, 3)
	self.phase = Window.Button(panel, 110, nil, function(button)
		Tab:PhaseMenu(button)
	end)
	self.phase:SetPoint("TOPRIGHT", -114, 3)
	self:CreateOwnTools(panel)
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
