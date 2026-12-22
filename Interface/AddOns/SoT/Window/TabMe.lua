-- My character: how far its BiS list (the guild's, or one the player made) is,
-- slot by slot or what is missing by raid, and the other gear for it, worn, in the bags and the bank. EPGP, loot and saving it for the website: the Guild tab.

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

-- The raid an item drops in: as the guild's lists write it ("Hyjal Summit
-- (20)"), other lists only name it somewhere in the source; nil: not a raid's.
local function raidNames()
	local out, seen = { { name = "Onyxia's Lair", find = "Onyxia" } }, {}
	for _, list in ipairs(Window.Web("bisLists") or {}) do
		for _, item in ipairs(list.items or {}) do
			local find = item.zone and item.zone:match("^(.-) %(%d+%)$")
			if find and not seen[find] then
				seen[find] = true
				out[#out + 1] = { name = item.zone, find = find }
			end
		end
	end
	return out
end

local function raidOf(item, raids)
	local from = Window.From(item)
	for _, raid in ipairs(raids) do
		if from:find(raid.find, 1, true) then
			return raid.name
		end
	end
end

-- What the list still misses: a heading ({ place, count }) and its items for
-- each raid, the one with most first, then the items from elsewhere.
local function byRaid(items)
	local raids, groups, at = raidNames(), {}, {}
	for _, item in ipairs(items) do
		local status = item.status or Bis:Mine(item.id)
		if status ~= "has" and status ~= "token" then
			local place = raidOf(item, raids) or false
			if not at[place] then
				groups[#groups + 1] = { place = place, items = {}, i = #groups }
				at[place] = groups[#groups]
			end
			table.insert(at[place].items, item)
		end
	end
	table.sort(groups, function(a, b)
		if (a.place == false) ~= (b.place == false) then
			return b.place == false
		elseif #a.items ~= #b.items then
			return #a.items > #b.items
		end
		return a.i < b.i
	end)
	local out = {}
	for _, group in ipairs(groups) do
		out[#out + 1] = { place = group.place or L("Elsewhere"), count = #group.items }
		for _, item in ipairs(group.items) do
			out[#out + 1] = item
		end
	end
	return out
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
	self.order = Window.Button(panel, 110, nil, function()
		SoTDB.meByRaid = not SoTDB.meByRaid or nil
		Window:Refresh()
	end)
	self.order:SetPoint("LEFT", self.whole, "RIGHT", 6, 0)
	self.places = {} -- the raids' headings
	self.bisText = Window.Text(panel, "GameFontDisable", WIDTH)
	self.bisText:SetPoint("TOPLEFT", 0, -70)
	self.bisText:SetWordWrap(true)
	self.more = Window.Text(panel, "GameFontDisableSmall")
	self.more:SetPoint("TOPRIGHT", 0, -34)
end

-- A raid's heading, in a line of its own among the rows.
function Me:PlaceHeading(i, y, height, line)
	local text = self.places[i]
	if not text then
		text = Window.Text(self.panel, "GameFontNormal")
		self.places[i] = text
	end
	text:ClearAllPoints()
	text:SetPoint("TOPLEFT", 0, y - math.floor((height - 12) / 2))
	text:SetText(line.place .. "  |cff888888" .. line.count .. "|r")
	text:Show()
end

-- Only the rows left over: hiding one under the mouse loses the click.
function Me:HideRows(rows, headings)
	for i = rows + 1, #self.slots do
		self.slots[i].item = nil
		self.slots[i]:Hide()
	end
	for i = headings + 1, #self.places do
		self.places[i]:Hide()
	end
end

function Me:PlaceRow(row, y, height)
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", 0, y)
	row:SetHeight(height)
	row.icon:SetSize(height - 4, height - 4)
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
	-- By raid the headings may make more lines than fit: lower rows then.
	local lines = list and (SoTDB.meByRaid and byRaid(list.items) or list.items) or {}
	local height = math.min(ROW, math.floor(SLOTS * ROW / math.max(#lines, 1)))
	if not SoTDB.meByRaid then
		height = ROW -- more than SLOTS: "+N more"
	end
	self.whole:ClearAllPoints()
	self.whole:SetPoint("TOPLEFT", 0, SLOTS_Y - math.min(math.max(#lines, 1) * height, SLOTS * ROW) - 8)
	self.order:SetShown(list ~= nil)
	self.order:SetText(SoTDB.meByRaid and L("By slot") or L("By raid"))
	self.more:SetText("")
	if not list then
		self.bisTitle:SetText("BiS")
		self.bar:Hide()
		self:HideRows(0, 0)
		self.bisText:SetText(Window.Web("bisLists") and L("No list for this character yet. Pick one on the website's My page, or make your own: BiS lists, Mine.")
			or L("No BiS lists yet: SoT Companion brings them from the website. Open it, then /reload."))
		return
	end
	local have, gear = 0, SoT.own:Gear()
	for _, item in ipairs(list.items) do
		have = have + ((item.status or Bis:Mine(item.id)) == "has" and 1 or 0)
	end
	local rows, headings = 0, 0
	for i, item in ipairs(lines) do
		local y = SLOTS_Y - (i - 1) * height
		if item.place then
			headings = headings + 1
			self:PlaceHeading(headings, y, height, item)
		elseif self.slots[rows + 1] then
			rows = rows + 1
			local row, status = self.slots[rows], item.status or Bis:Mine(item.id)
			self:PlaceRow(row, y, height)
			Window.FillItem(row, item)
			fillGear(row, gear[(item.key or ""):match("^%a*")], item.id)
			local mark = Window.EnchantMark(item)
			row.enchant.text:SetText(mark .. (mark ~= "" and " " or "") .. (item.enchant or ""))
			row.enchant:SetShown((item.enchant or "") ~= "")
			row.side:SetText(status == "has" and Window.HasText(item.id) or status == "token" and "|cffff9919" .. L("token won") .. "|r"
				or Window.From(item))
		end
	end
	self:HideRows(rows, headings)
	self.bisTitle:SetText(string.format(L("%sBiS - %s: %d of %d"), list.own and "" or Bis.SpecIcon(list.class, list.spec, 16), list.spec, have, #list.items))
	self.bar:SetMinMaxValues(0, math.max(#list.items, 1))
	self.bar:SetValue(have)
	self.bar:Show()
	self.bisText:SetText(#lines == 0 and L("Nothing left to get on this list.") or "")
	if not SoTDB.meByRaid and #list.items > SLOTS then
		self.more:SetText(string.format(L("+%d more"), #list.items - SLOTS))
	end
end

function Me:Refresh()
	local name = SoT.raid.UnitFullName("player") or "?"
	local _, class = UnitClass("player")
	self.name:SetText(Bis.ClassColor(not SoT.raid.IsSecret(class) and class or nil) .. name .. "|r")

	self:RefreshBis()
end
