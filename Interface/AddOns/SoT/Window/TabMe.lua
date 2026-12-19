-- My character: EP / GP and recent loot (the website's), how far its BiS
-- list (the guild's, or one the player made) is slot by slot, and when the addon last saved the character.

local _, SoT = ...
local Window, Bis = SoT.window, SoT.bis

local Me = { title = "My character" }
Window.tabs.me = Me

local LEFT, RIGHT = 520, 540 -- the left column's width; where the right one starts
local ROW = 22
local PICK = 200 -- the list dropdown
local SLOTS_Y = -68 -- where the items start
local SLOTS, LOOT = 17, 10 -- the longest list has 17 items

-- As in SoT_EPGP's standings (TabEPGP.lua).
local EP_COLOR, GP_COLOR, PR_COLOR, NEGATIVE = "|cff4de64d", "|cffff8c33", "|cffffd100", "|cffff4d4d"

local function amount(format, value, color)
	if not value then
		return "|cff888888-|r"
	end
	return (value < 0 and NEGATIVE or color) .. string.format(format, value) .. "|r"
end

local function heading(panel, label, x, y)
	local fs = Window.Text(panel, "GameFontNormal")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(label)
	return fs
end

local function enchantTooltip(mark)
	local item = mark.row.item
	if not item or not item.enchant then
		return
	end
	local state, text, bagged = Bis:WornEnchant(item.slot, item.id, item.enchant)
	GameTooltip:SetOwner(mark, "ANCHOR_RIGHT")
	GameTooltip:SetText("Enchant: " .. item.slot)
	GameTooltip:AddLine("On the list: " .. item.enchant, 0.41, 0.8, 0.94, true)
	if state == "other" then
		GameTooltip:AddLine((bagged and "The one in your bags has another: " or "You have another one: ") .. (text or "not the list's"), 1, 0.6, 0.1, true)
	elseif state == "enchanted" then
		GameTooltip:AddLine((bagged and "In your bags: " or "You have: ") .. (text or "an enchant"), 0.12, 1, 0.12, true)
	else
		GameTooltip:AddLine(state == "empty" and "Nothing worn in this slot" or bagged and "The one in your bags isn't enchanted" or "What you wear isn't enchanted", 1, 0.3, 0.3, true)
	end
	GameTooltip:Show()
end

-- Between the item and where it drops: is the slot enchanted.
local function addEnchantMark(row, x)
	local mark = CreateFrame("Frame", nil, row)
	mark:SetSize(ROW, ROW)
	mark:SetPoint("LEFT", x, 0)
	mark:EnableMouse(true)
	mark.row = row
	mark.text = Window.Text(mark)
	mark.text:SetPoint("CENTER")
	mark:SetScript("OnEnter", enchantTooltip)
	mark:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	row.enchant = mark
	row.side:SetFontObject("GameFontHighlightSmall") -- white, as in the BiS lists
	row.side:ClearAllPoints()
	row.side:SetPoint("LEFT", x + ROW + 6, 0)
	row.side:SetWidth(LEFT - 10 - x - ROW - 8)
end

local function rows(panel, count, x, y, width, nameWidth)
	local out = {}
	for i = 1, count do
		local row = Window.ItemRow(panel, width, ROW, 0)
		row:SetPoint("TOPLEFT", x, y - (i - 1) * ROW)
		row.name = Window.Text(row, "GameFontHighlight", nameWidth)
		row.name:SetPoint("LEFT", ROW + 2, 0)
		row.side = Window.Text(row, "GameFontDisableSmall", width - nameWidth - ROW - 10)
		row.side:SetPoint("LEFT", ROW + nameWidth + 8, 0)
		row:Hide()
		out[i] = row
	end
	return out
end

-- The dropdown's lists: the guild's and the own ones.
local function listMenu(root)
	for _, kind in ipairs(Me.lists or {}) do
		root:CreateRadio(kind.label, function()
			return kind.key == Me.openKey
		end, function()
			SoTDB.meList = kind.key
			Window:Refresh()
		end)
	end
end

function Me:Create(panel)
	self.name = Window.Text(panel, "GameFontNormalLarge")
	self.name:SetPoint("TOPLEFT", 0, -2)
	-- Which list: the guild's, or one of the own ones.
	self.pick = Window.Dropdown(panel, PICK, listMenu)
	self.pick:SetPoint("TOPRIGHT", panel, "TOPLEFT", LEFT - 10, 2)

	self.bisTitle = heading(panel, "", 0, -30)
	local bar = CreateFrame("StatusBar", nil, panel)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetStatusBarColor(0.41, 0.8, 0.94)
	bar:SetSize(LEFT - 10, 10)
	bar:SetPoint("TOPLEFT", 0, -50)
	local back = bar:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(1, 1, 1, 0.08)
	self.bar = bar
	self.slots = rows(panel, SLOTS, 0, SLOTS_Y, LEFT - 10, 240)
	for _, row in ipairs(self.slots) do
		addEnchantMark(row, ROW + 244)
	end
	self.whole = Window.Button(panel, 110, "Whole list", function()
		Window.tabs.bis:OpenOwn(Me.ownId)
	end)
	self.bisText = Window.Text(panel, "GameFontDisable", LEFT - 10)
	self.bisText:SetPoint("TOPLEFT", 0, -70)
	self.bisText:SetWordWrap(true)
	self.more = Window.Text(panel, "GameFontDisableSmall")
	self.more:SetPoint("TOPRIGHT", panel, "TOPLEFT", LEFT - 10, -32)

	heading(panel, "EPGP", RIGHT, -2)
	self.standing = {}
	for i, label in ipairs({ "EP", "GP", "PR" }) do
		local x = RIGHT + (i - 1) * 90
		local head = Window.Text(panel, "GameFontDisableSmall")
		head:SetPoint("TOPLEFT", x, -24)
		head:SetText(label)
		local value = Window.Text(panel, "GameFontHighlight")
		value:SetPoint("TOPLEFT", x, -44)
		self.standing[i] = { head = head, value = value }
	end
	local rule = panel:CreateTexture(nil, "ARTWORK")
	rule:SetPoint("TOPLEFT", RIGHT, -39)
	rule:SetSize(270, 1)
	rule:SetColorTexture(1, 0.82, 0, 0.2)
	self.standingRule = rule
	self.standingText = Window.Text(panel, "GameFontDisable", 510)
	self.standingText:SetPoint("TOPLEFT", RIGHT, -24)

	heading(panel, "My recent loot", RIGHT, -78)
	self.loot = rows(panel, LOOT, RIGHT, -100, 510, 260)
	self.lootText = Window.Text(panel, "GameFontDisable")
	self.lootText:SetPoint("TOPLEFT", RIGHT, -102)

	heading(panel, "Your character on the website", RIGHT, -336)
	self.saved = Window.Text(panel, "GameFontHighlightSmall", 510)
	self.saved:SetPoint("TOPLEFT", RIGHT, -356)
	self.saved:SetWordWrap(true)
	Window.Button(panel, 110, "Save now", function()
		SlashCmdList.SOTCHARSYNC("export")
		Window:Refresh()
	end):SetPoint("TOPLEFT", RIGHT, -412)
end

function Me:RefreshBis()
	-- The guild's list and the own ones that have an item, a tab each;
	-- SoTDB.meList: the last one picked ("main" or an own list's uid). An own
	-- one first, until the player picks.
	local lists, at = {}, nil
	local main = Bis:MyList()
	if main then
		lists[1] = { key = "main", label = "Guild", list = main }
	end
	for _, own in ipairs(SoT.own:Lists()) do
		local list = SoT.own:List(own.uid)
		if list then
			lists[#lists + 1] = { key = own.uid, label = own.name, list = list }
		end
	end
	for i, kind in ipairs(lists) do
		if kind.key == SoTDB.meList then
			at = i
		end
	end
	at = at or (main and #lists > 1 and 2) or 1
	local open = lists[at]
	local list = open and open.list
	self.ownId = list and list.uid
	self.lists, self.openKey = lists, open and open.key
	self.pick:SetShown(#lists > 1)
	self.pick:OverrideText(open and open.label or "")
	self.whole:ClearAllPoints()
	self.whole:SetPoint("TOPLEFT", 0, SLOTS_Y - math.min(list and #list.items or 1, SLOTS) * ROW - 8)
	-- Only the rows left over: hiding one under the mouse loses the click.
	for i = (list and #list.items or 0) + 1, #self.slots do
		self.slots[i].item = nil
		self.slots[i]:Hide()
	end
	self.more:SetText("")
	if not list then
		self.bisTitle:SetText("BiS")
		self.bar:Hide()
		self.bisText:SetText(Window.Web("bisLists") and "No list for this character yet. Pick one on the website's My page, or make your own: BiS lists, Mine."
			or "No BiS lists from the website yet.")
		return
	end
	local have = 0
	for i, item in ipairs(list.items) do
		local status = item.status or Bis:Mine(item.id)
		if status == "has" then
			have = have + 1
		end
		local row = self.slots[i]
		if row then
			Window.FillItem(row, item)
			local mark = Window.EnchantMark(item)
			row.enchant.text:SetText(mark)
			row.enchant:SetShown(mark ~= "")
			row.side:SetText(status == "has" and Window.HasText(item.id) or status == "token" and "|cffff9919token won|r"
				or Window.From(item))
		end
	end
	self.bisTitle:SetText(string.format("%sBiS - %s: %d of %d", list.own and "" or Bis.SpecIcon(list.class, list.spec, 16), list.spec, have, #list.items))
	self.bar:SetMinMaxValues(0, math.max(#list.items, 1))
	self.bar:SetValue(have)
	self.bar:Show()
	self.bisText:SetText("")
	if #list.items > SLOTS then
		self.more:SetText("+" .. (#list.items - SLOTS) .. " more")
	end
end

function Me:Refresh()
	local name = SoT.raid.UnitFullName("player") or "?"
	local _, class = UnitClass("player")
	self.name:SetText(Bis.ClassColor(not SoT.raid.IsSecret(class) and class or nil) .. name .. "|r")

	local epgp = Window.Web("myEpgp")
	local s = epgp and epgp[name]
	s = type(s) == "table" and s or nil
	local amounts = s and { amount("%d", s.ep or 0, EP_COLOR), amount("%d", s.gp or 0, GP_COLOR), amount("%.2f", s.pr, PR_COLOR) }
	for column, cell in ipairs(self.standing) do
		cell.head:SetShown(s ~= nil)
		cell.value:SetShown(s ~= nil)
		cell.value:SetText(amounts and amounts[column] or "")
	end
	self.standingRule:SetShown(s ~= nil)
	self.standingText:SetText(s and "" or epgp and "Link this character to your account on the website." or "Not from the website yet.")

	self:RefreshBis()

	local loot = Window.Web("myLoot")
	self.lootText:SetText(loot and "No loot yet." or "Not from the website yet.")
	loot = loot or {}
	for i, row in ipairs(self.loot) do
		local item = loot[i]
		if item then
			Window.FillItem(row, item)
			row.side:SetText((item.at and date("%d.%m.%Y", item.at) or "") .. (item.character ~= name and item.character
				and ("  " .. item.character) or ""))
		else
			row.item = nil
			row:Hide()
		end
	end
	self.lootText:SetShown(#loot == 0)

	local saved = SoTDB.chars and SoTDB.chars.characters and SoTDB.chars.characters[name]
	self.saved:SetText(saved and ("Saved " .. Window.Ago(saved.updatedAt)
		.. ". The game writes it out at logout or /reload, then SoT Companion uploads it.")
		or "Not saved yet. Only characters in the guild are.")
end
