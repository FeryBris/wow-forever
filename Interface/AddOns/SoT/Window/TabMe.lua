-- My character: EP / GP and recent loot (the website's), how far its BiS
-- list (its own when the player made one, the guild's for the main spec or the off-spec) is slot by slot, and when the addon last saved the character.

local _, SoT = ...
local Window, Bis = SoT.window, SoT.bis

local Me = { title = "My character" }
Window.tabs.me = Me

local LEFT, RIGHT = 440, 460 -- the left column's width; where the right one starts
local ROW = 22
local SLOTS, LOOT = 17, 10 -- the longest list has 17 items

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
	local state, text, bagged = Bis:WornEnchant(item.slot, item.id)
	GameTooltip:SetOwner(mark, "ANCHOR_RIGHT")
	GameTooltip:SetText("Enchant: " .. item.slot)
	GameTooltip:AddLine("On the list: " .. item.enchant, 0.41, 0.8, 0.94, true)
	if state == "enchanted" then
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
	self.name = Window.Text(panel, "GameFontNormalLarge")
	self.name:SetPoint("TOPLEFT", 0, 0)
	self.standing = Window.Text(panel, "GameFontHighlight")
	self.standing:SetPoint("TOPLEFT", 0, -24)

	self.bisTitle = heading(panel, "", 0, -54)
	local bar = CreateFrame("StatusBar", nil, panel)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetStatusBarColor(0.41, 0.8, 0.94)
	bar:SetSize(LEFT - 10, 10)
	bar:SetPoint("TOPLEFT", 0, -74)
	local back = bar:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(1, 1, 1, 0.08)
	self.bar = bar
	self.slots = rows(panel, SLOTS, 0, -92, LEFT - 10, 200)
	for _, row in ipairs(self.slots) do
		addEnchantMark(row, ROW + 204)
	end
	self.bisText = Window.Text(panel, "GameFontDisable", LEFT - 10)
	self.bisText:SetPoint("TOPLEFT", 0, -94)
	self.bisText:SetWordWrap(true)
	Window.Button(panel, 110, "Whole list", function()
		Window.tabs.bis:OpenOwn(Me.isOwn, Me.isOff)
	end):SetPoint("BOTTOMLEFT", 0, 4)
	self.switch = Window.Button(panel, 130, nil, function()
		SoTDB.meList = Me.nextList
		Window:Refresh()
	end)
	self.switch:SetPoint("BOTTOMLEFT", 114, 4)
	self.more = Window.Text(panel, "GameFontDisableSmall")
	self.more:SetPoint("BOTTOMLEFT", 252, 9)

	heading(panel, "My recent loot", RIGHT, -54)
	self.loot = rows(panel, LOOT, RIGHT, -76, 410, 210)
	self.lootText = Window.Text(panel, "GameFontDisable")
	self.lootText:SetPoint("TOPLEFT", RIGHT, -78)

	heading(panel, "Your character on the website", RIGHT, -336)
	self.saved = Window.Text(panel, "GameFontHighlightSmall", 410)
	self.saved:SetPoint("TOPLEFT", RIGHT, -356)
	self.saved:SetWordWrap(true)
	Window.Button(panel, 110, "Save now", function()
		SlashCmdList.SOTCHARSYNC("export")
		Window:Refresh()
	end):SetPoint("TOPLEFT", RIGHT, -412)
end

function Me:RefreshBis()
	-- The lists there are, the button goes round them; SoTDB.meList: the last
	-- one picked.
	local lists, at = {}, 1
	for _, kind in ipairs({
		{ key = "mine", label = "Show mine", list = SoT.own:List() },
		{ key = "main", label = "Show main spec", list = Bis:MyList() },
		{ key = "off", label = "Show off-spec", list = Bis:MyList(true) },
	}) do
		if kind.list then
			lists[#lists + 1] = kind
			if kind.key == SoTDB.meList then
				at = #lists
			end
		end
	end
	local open, following = lists[at], lists[at % math.max(#lists, 1) + 1]
	local list = open and open.list
	self.isOwn, self.isOff = open ~= nil and open.key == "mine", open ~= nil and open.key == "off"
	self.nextList = following and following.key
	self.switch:SetShown(#lists > 1)
	self.switch:SetText(following and following.label or "")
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
		local status = item.status or self.isOff and Bis:OffMine(item.id) or Bis:Mine(item.id)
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
	self.bisTitle:SetText(string.format("%sBiS%s - %s: %d of %d", list.own and "" or Bis.SpecIcon(list.class, list.spec, 16), self.isOff and " off-spec" or "", list.spec, have, #list.items))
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
	self.standing:SetText(type(s) == "table" and string.format("EP |cffffffff%d|r   GP |cffffffff%d|r   PR |cffffffff%s|r",
		s.ep or 0, s.gp or 0, s.pr and string.format("%.2f", s.pr) or "-")
		or epgp and "|cff888888EP / GP: link this character to your account on the website.|r"
		or "|cff888888EP / GP: not from the website yet.|r")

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
