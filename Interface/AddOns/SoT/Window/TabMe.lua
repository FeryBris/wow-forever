-- My character: how far its BiS list (the guild's, or one the player made) is,
-- slot by slot, and the other gear for it, worn, in the bags and the bank. EPGP, loot and saving it for the website: the Guild tab.

local _, SoT = ...
local L = SoT.L
local Window, Bis = SoT.window, SoT.bis

local Me = { title = "My character" }
Window.tabs.me = Me

local WIDTH = Window.WIDTH - 2 * Window.PAD
local NAME, FROM, ENCHANT, GEAR = 240, 274, 580, 796 -- the name's width; where the other columns start
local GEAR_SIZE, GEARS = 20, 11 -- the icons at the end, and how many
local ROW = 22
local PICK = 200 -- the list dropdown
local SLOTS_Y = -68 -- where the items start
local SLOTS = 17 -- the longest list has that many

local function enchantTooltip(mark)
	local item = mark.row.item
	if not item or not item.enchant then
		return
	end
	local state, text, bagged = Bis:WornEnchant(item.slot, item.id, item.enchant)
	GameTooltip:SetOwner(mark, "ANCHOR_RIGHT")
	GameTooltip:SetText(L("Enchant: ") .. L(item.slot))
	GameTooltip:AddLine(L("On the list: ") .. item.enchant, 0.41, 0.8, 0.94, true)
	if state == "other" then
		GameTooltip:AddLine((bagged and L("The one in your bags has another: ") or L("You have another one: ")) .. (text or L("not the list's")), 1, 0.6, 0.1, true)
	elseif state == "enchanted" then
		GameTooltip:AddLine((bagged and L("In your bags: ") or L("You have: ")) .. (text or L("an enchant")), 0.12, 1, 0.12, true)
	else
		GameTooltip:AddLine(state == "empty" and L("Nothing worn in this slot") or bagged and L("The one in your bags isn't enchanted") or L("What you wear isn't enchanted"), 1, 0.3, 0.3, true)
	end
	SoT.TipFonts(GameTooltip)
	GameTooltip:Show()
end

-- The list's enchant, and whether the slot has it.
local function addEnchantMark(row)
	local mark = CreateFrame("Frame", nil, row)
	mark:SetSize(GEAR - ENCHANT - 8, ROW)
	mark:SetPoint("LEFT", ENCHANT, 0)
	mark:EnableMouse(true)
	mark.row = row
	mark.text = Window.Text(mark, "GameFontDisableSmall", GEAR - ENCHANT - 8)
	mark.text:SetPoint("LEFT")
	mark:SetScript("OnEnter", enchantTooltip)
	mark:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	mark:SetScript("OnMouseUp", function(_, button) -- it lies over the row
		row:Click(button)
	end)
	row.enchant = mark
	row.side:SetFontObject("GameFontHighlightSmall") -- white, as in the BiS lists
	row.side:ClearAllPoints()
	row.side:SetPoint("LEFT", FROM, 0)
	row.side:SetWidth(ENCHANT - FROM - 10)
end

-- The other gear for the slot, as icons at the row's end; never the item itself.
local function fillGear(row, gear, itemID)
	local shown, more = 0, 0
	for _, item in ipairs(gear or {}) do
		if item.id ~= itemID and shown < GEARS then
			shown = shown + 1
			local icon = row.gear[shown]
			if not icon then
				icon = Window.ItemRow(row, GEAR_SIZE, ROW, 1)
				icon:SetPoint("LEFT", GEAR + (shown - 1) * GEAR_SIZE, 0)
				icon.noDetails, icon.onPick = true, function() end -- the player has it
				row.gear[shown] = icon
			end
			Window.FillItem(icon, item)
			Window.MarkHave(icon, item.id, item.where)
		elseif item.id ~= itemID then
			more = more + 1
		end
	end
	for i = shown + 1, #row.gear do
		row.gear[i].item = nil
		row.gear[i]:Hide()
	end
	row.moreGear:SetText(more > 0 and "+" .. more or "")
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
	self.pick:SetPoint("TOPRIGHT", 0, 2)

	self.bisTitle = Window.Heading(panel, "", 0, -30)
	local bar = CreateFrame("StatusBar", nil, panel)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetStatusBarColor(0.41, 0.8, 0.94)
	bar:SetSize(WIDTH, 10)
	bar:SetPoint("TOPLEFT", 0, -50)
	local back = bar:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(1, 1, 1, 0.08)
	self.bar = bar
	self.slots = Window.ItemRows(panel, SLOTS, 0, SLOTS_Y, WIDTH, ROW, NAME)
	for _, row in ipairs(self.slots) do
		addEnchantMark(row)
		row.gear = {}
		row.moreGear = Window.Text(row, "GameFontDisableSmall")
		row.moreGear:SetPoint("LEFT", GEAR + GEARS * GEAR_SIZE + 2, 0)
	end
	self.whole = Window.Button(panel, 110, L("Whole list"), function()
		Window.tabs.bis:OpenOwn(Me.ownId)
	end)
	self.bisText = Window.Text(panel, "GameFontDisable", WIDTH)
	self.bisText:SetPoint("TOPLEFT", 0, -70)
	self.bisText:SetWordWrap(true)
	self.more = Window.Text(panel, "GameFontDisableSmall")
	self.more:SetPoint("TOPRIGHT", 0, -34)
end

function Me:RefreshBis()
	-- The guild's list and the own ones that have an item, a tab each;
	-- SoTDB.meList: the last one picked ("main" or an own list's uid). An own
	-- one first, until the player picks.
	local lists, at = {}, nil
	local main = Bis:MyList()
	if main then
		lists[1] = { key = "main", label = L("Guild"), list = main }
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
		self.bisText:SetText(Window.Web("bisLists") and L("No list for this character yet. Pick one on the website's My page, or make your own: BiS lists, Mine.")
			or L("No BiS lists from the website yet."))
		return
	end
	local have, gear = 0, SoT.own:Gear()
	for i, item in ipairs(list.items) do
		local status = item.status or Bis:Mine(item.id)
		if status == "has" then
			have = have + 1
		end
		local row = self.slots[i]
		if row then
			Window.FillItem(row, item)
			fillGear(row, gear[(item.key or ""):match("^%a*")], item.id)
			local mark = Window.EnchantMark(item)
			row.enchant.text:SetText(mark .. (mark ~= "" and " " or "") .. (item.enchant or ""))
			row.enchant:SetShown((item.enchant or "") ~= "")
			row.side:SetText(status == "has" and Window.HasText(item.id) or status == "token" and "|cffff9919" .. L("token won") .. "|r"
				or Window.From(item))
		end
	end
	self.bisTitle:SetText(string.format(L("%sBiS - %s: %d of %d"), list.own and "" or Bis.SpecIcon(list.class, list.spec, 16), list.spec, have, #list.items))
	self.bar:SetMinMaxValues(0, math.max(#list.items, 1))
	self.bar:SetValue(have)
	self.bar:Show()
	self.bisText:SetText("")
	if #list.items > SLOTS then
		self.more:SetText(string.format(L("+%d more"), #list.items - SLOTS))
	end
end

function Me:Refresh()
	local name = SoT.raid.UnitFullName("player") or "?"
	local _, class = UnitClass("player")
	self.name:SetText(Bis.ClassColor(not SoT.raid.IsSecret(class) and class or nil) .. name .. "|r")

	self:RefreshBis()
end
