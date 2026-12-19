-- My character: EP / GP and recent loot (the website's), how far its BiS
-- list (the guild's, or one the player made) is slot by slot, and when the addon last saved the character.

local _, SoT = ...
local Window, Bis = SoT.window, SoT.bis

local Me = { title = "My character" }
Window.tabs.me = Me

local LEFT, RIGHT = 520, 540 -- the left column's width; where the right one starts
local ROW = 22
local WHOLE = 110 -- the Whole list button
local SLOTS, LOOT = 17, 10 -- the longest list has 17 items

-- As in SoT_EPGP's standings (TabEPGP.lua).
local EP_COLOR, GP_COLOR, PR_COLOR, NEGATIVE = "|cff4de64d", "|cffff8c33", "|cffffd100", "|cffff4d4d"

local function amount(label, format, value, color)
	if not value then
		return label .. " |cff888888-|r"
	end
	return label .. " " .. (value < 0 and NEGATIVE or color) .. string.format(format, value) .. "|r"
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

function Me:Create(panel)
	-- Which list: the guild's, or one of the own ones.
	self.listTabs, self.tabsPanel = {}, panel
	Window.SubRule(panel)
	Window.Button(panel, WHOLE, "Whole list", function()
		Window.tabs.bis:OpenOwn(Me.ownId)
	end):SetPoint("TOPRIGHT", 0, 3)
	local body = CreateFrame("Frame", nil, panel)
	body:SetPoint("TOPLEFT", 0, -30)
	body:SetPoint("BOTTOMRIGHT")
	panel = body

	self.name = Window.Text(panel, "GameFontNormalLarge")
	self.name:SetPoint("TOPLEFT", 0, 0)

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
	self.slots = rows(panel, SLOTS, 0, -68, LEFT - 10, 240)
	for _, row in ipairs(self.slots) do
		addEnchantMark(row, ROW + 244)
	end
	self.bisText = Window.Text(panel, "GameFontDisable", LEFT - 10)
	self.bisText:SetPoint("TOPLEFT", 0, -70)
	self.bisText:SetWordWrap(true)
	self.more = Window.Text(panel, "GameFontDisableSmall")
	self.more:SetPoint("TOPRIGHT", panel, "TOPLEFT", LEFT - 10, -32)

	heading(panel, "EP / GP", RIGHT, -2)
	self.standing = Window.Text(panel, "GameFontHighlight")
	self.standing:SetPoint("TOPLEFT", RIGHT, -24)

	heading(panel, "My recent loot", RIGHT, -58)
	self.loot = rows(panel, LOOT, RIGHT, -80, 510, 260)
	self.lootText = Window.Text(panel, "GameFontDisable")
	self.lootText:SetPoint("TOPLEFT", RIGHT, -82)

	heading(panel, "Your character on the website", RIGHT, -336)
	self.saved = Window.Text(panel, "GameFontHighlightSmall", 510)
	self.saved:SetPoint("TOPLEFT", RIGHT, -356)
	self.saved:SetWordWrap(true)
	Window.Button(panel, 110, "Save now", function()
		SlashCmdList.SOTCHARSYNC("export")
		Window:Refresh()
	end):SetPoint("TOPLEFT", RIGHT, -412)
end

function Me:RefreshTabs(lists, open)
	local room = Window.WIDTH - 2 * Window.PAD - WHOLE - 10
	local width = math.min(130, math.floor(room / math.max(#lists, 1)))
	for i = 1, math.max(#lists, #self.listTabs) do
		local b = self.listTabs[i]
		if not b then
			b = Window.SubTab(self.tabsPanel, width, "")
			b:SetScript("OnClick", function(self)
				SoTDB.meList = self.key
				Window:Refresh()
			end)
			self.listTabs[i] = b
		end
		local kind = lists[i]
		b:SetShown(kind ~= nil)
		if kind then
			b.key = kind.key
			b:SetWidth(width - 2)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", (i - 1) * width, 0)
			b.label:SetText(SoT.own.Short(kind.label, math.floor(width / 8)))
			b:SetActive(kind == open)
		end
	end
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
	self:RefreshTabs(lists, open)
	for _, row in ipairs(self.slots) do
		row:Hide()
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
	self.standing:SetText(type(s) == "table" and table.concat({ amount("EP", "%d", s.ep or 0, EP_COLOR),
		amount("GP", "%d", s.gp or 0, GP_COLOR), amount("PR", "%.2f", s.pr, PR_COLOR) }, "   ")
		or epgp and "|cff888888Link this character to your account on the website.|r"
		or "|cff888888Not from the website yet.|r")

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
