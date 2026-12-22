-- The members' SoT window: tabs Guild | My character | BiS lists |
-- Settings | Help (TabRaids.lua, TabMe.lua, TabBis.lua, TabSettings.lua, Help.lua). What it shows of
-- the website comes in SoT_WebData (WebData.lua, written by SoT Companion).
--
-- /sot opens it; with SoT_EPGP (council) /sot is the council's window and
-- this one is /sot me. Also in the minimap's addon list
-- (AddonCompartmentFunc in the .toc).
--
-- A tab: { title, Create = fn(self, panel), Refresh = fn(self), Open = fn(self) }
-- - Create once, Refresh when shown and when items / gear change, Open
-- (optional) each time the player goes to the tab.

local _, SoT = ...
local L = SoT.L

local Window = { tabs = {} }
SoT.window = Window

Window.WIDTH = 1080
Window.HEIGHT = 600
Window.PAD = 14
local TAB_ORDER = { "raids", "me", "bis", "settings", "help" }

-- The game's green ready check, in a text: the character has the item.
Window.CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:16:16|t"
-- Enchanted, but not as the list says. ReadyCheck-Ready is green and can't be
-- tinted; this one is gold.
Window.OTHER = "|TInterface\\Buttons\\UI-CheckBox-Check:18:18:0:0:32:32:0:32:0:32:255:140:30|t"
Window.CROSS = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:16:16|t"

local WHERE = { equipped = "Equipped", bags = "In bags", bank = "In bank" }

-- The border of an item's icon when the character has it: worn, or only in
-- the bags or the bank. Thin and see-through: 2 px of full colour was too loud
-- (owner, 2026-12-19).
local HAVE_ALPHA = 0.7
Window.HAVE = { equipped = { 0.12, 0.85, 0.12, hex = "|cff1eff1e" }, bags = { 0.2, 0.65, 0.85, hex = "|cff1accff" } }
Window.HAVE.bank = Window.HAVE.bags

-- The check, and where the item is.
function Window.HasText(itemID)
	return Window.CHECK .. " |cff1eff1e" .. L(WHERE[SoT.bis.Where(itemID)] or "Not on you") .. "|r"
end

-- The list has an enchant for the item: whether the character's copy of it is
-- enchanted (worn or in the bags), without one what is worn in its slot; an
-- orange check for another enchant than the list's. ""
-- when the list has no enchant or it can't be told (in the bank).
function Window.EnchantMark(item)
	local state = item.enchant and item.enchant ~= "" and SoT.bis:WornEnchant(item.slot, item.id, item.enchant)
	if not state or state == "bank" then
		return ""
	end
	return state == "enchanted" and Window.CHECK or state == "other" and Window.OTHER or Window.CROSS
end

-- Shared widgets -------------------------------------------------------------

function Window.Text(parent, font, width)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	if width then
		fs:SetWidth(width)
	end
	return fs
end

function Window.Button(parent, width, label, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	if label then
		b:SetText(label)
	end
	if onClick then
		b:SetScript("OnClick", onClick)
	end
	return b
end

-- The game's own dropdown. fill(root) says what's in it, at every opening (and
-- once here); d:OverrideText(text): what it shows closed.
function Window.Dropdown(parent, width, fill)
	local d = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	d:SetWidth(width)
	d:SetupMenu(function(_, root)
		root:SetMinimumWidth(width)
		fill(root)
		SoT.MenuFonts(root)
	end)
	return d
end

-- A flat tab: the label, a gold line under the open one. b:SetActive(open).
function Window.Tab(parent, width, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, 26)
	b.label = Window.Text(b, "GameFontNormal")
	b.label:SetPoint("CENTER", 0, 1)
	b.label:SetText(label)
	b.back = b:CreateTexture(nil, "BACKGROUND")
	b.back:SetAllPoints()
	b.back:SetColorTexture(1, 0.82, 0, 0.08)
	b.line = b:CreateTexture(nil, "ARTWORK")
	b.line:SetPoint("BOTTOMLEFT")
	b.line:SetPoint("BOTTOMRIGHT")
	b.line:SetHeight(2)
	b.line:SetColorTexture(1, 0.82, 0, 1)
	local hover = b:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	hover:SetColorTexture(1, 1, 1, 0.06)
	b:SetScript("OnClick", onClick)
	function b:SetActive(on)
		self.active = on
		self.back:SetShown(on)
		self.line:SetShown(on)
		if on then
			self.label:SetTextColor(1, 1, 1)
		else
			self.label:SetTextColor(0.75, 0.62, 0.1)
		end
	end
	return b
end

-- A smaller one, for a tab's own tabs; Window.SubRule(panel): the line below.
function Window.SubTab(parent, width, label, onClick)
	local b = Window.Tab(parent, width, label, onClick)
	b:SetHeight(22)
	b.label:SetFontObject("GameFontNormalSmall")
	return b
end

function Window.SubRule(panel)
	local rule = panel:CreateTexture(nil, "ARTWORK")
	rule:SetPoint("TOPLEFT", 0, -22)
	rule:SetPoint("TOPRIGHT", 0, -22)
	rule:SetHeight(1)
	rule:SetColorTexture(1, 0.82, 0, 0.2)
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

-- "Boss - Raid" of a BiS item.
function Window.From(item)
	local from = item.source or ""
	if item.zone and item.zone ~= item.source then
		from = from .. (from ~= "" and " - " or "") .. item.zone
	end
	return from
end

-- In the quality's colour once the client knows the item.
function Window.ItemName(item)
	local name, _, quality = C_Item.GetItemInfo(item.id)
	local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	return (color and color.hex or "|cffffffff") .. (name or item.name or "?") .. "|r"
end

-- What you wear beside an item's tooltip only while Shift is down. The game
-- shows it at once with its "alwaysCompareItems" setting on (the default), and
-- again whenever the tooltip refreshes, hence every frame. Call after Show().
local compare = CreateFrame("Frame")
compare:Hide()

local function updateCompare()
	if not GameTooltip:IsShown() or GameTooltip:GetOwner() ~= compare.owner then
		compare:Hide() -- another tooltip by now: not ours to change
		return
	end
	local shift = IsShiftKeyDown()
	if shift and not compare.shift then
		GameTooltip_ShowCompareItem(GameTooltip)
	elseif not shift then
		ShoppingTooltip1:Hide()
		ShoppingTooltip2:Hide()
	end
	compare.shift = shift
end
compare:SetScript("OnUpdate", updateCompare)

function Window.CompareOnShift(owner)
	compare.owner, compare.shift = owner, false
	compare:Show()
	updateCompare()
end

local MAX_ALTS = 25

local function showTooltip(row)
	local item = row.item
	if not item or not item.id then
		return
	end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetItemByID(item.id)
	local itemLines = GameTooltip:NumLines()
	local where = row.have or SoT.bis.Owned(item.id) and SoT.bis.Where(item.id)
	if where then
		GameTooltip:AddLine(Window.HAVE[where].hex .. L(WHERE[where]) .. "|r")
	end
	local function extra(label, value)
		if value and value ~= "" then
			GameTooltip:AddLine(label .. value, 0.41, 0.8, 0.94, true)
		end
	end
	extra(L("From: "), Window.From(item))
	extra(L("Token: "), item.token)
	extra(L("Enchant: "), item.enchant)
	if row.marksEnchant and item.enchant and item.enchant ~= "" then
		local state, text = SoT.bis:WornEnchant(item.slot, item.id, item.enchant)
		if state == "other" then
			GameTooltip:AddLine(L("You have another one: ") .. (text or L("not the list's")), 1, 0.6, 0.1, true)
		end
	end
	extra("", item.note)
	extra(L("Rank: "), item.rank)
	local alts = type(item.alts) == "table" and item.alts or {}
	if #alts > 0 then
		GameTooltip:AddLine(L("Next on the list:"), 1, 0.82, 0)
	end
	for i = 1, math.min(#alts, MAX_ALTS) do
		local alt = alts[i]
		local from = Window.From(alt)
		GameTooltip:AddLine(Window.ItemName(alt) .. (alt.rank and " |cffffffff" .. alt.rank .. "|r" or "")
			.. (from ~= "" and " |cff888888- " .. from .. "|r" or ""), 1, 1, 1, true)
	end
	if #alts > MAX_ALTS then
		GameTooltip:AddLine(string.format(L("+%d more"), #alts - MAX_ALTS), 0.53, 0.53, 0.53)
	end
	if not row.noDetails then
		GameTooltip:AddLine(L("Click: how to get it"), 0.53, 0.53, 0.53)
	end
	if #SoT.own:Places(nil, item.id) > 0 then
		GameTooltip:AddLine(L("Right-click: add it to your list"), 0.53, 0.53, 0.53)
	end
	SoT.TipFonts(GameTooltip, itemLines)
	GameTooltip:Show()
	Window.CompareOnShift(row)
end

-- Right-click on an item: which own list it goes on, and what it replaces there.
local function showMenu(owner, item)
	if not (MenuUtil and MenuUtil.CreateContextMenu) then
		return
	end
	local Own = SoT.own
	GameTooltip:Hide()
	local function add(uid, key)
		local added, list = Own:Add(uid, item.id, key)
		if added then
			SoT.Print(string.format(L("%s is on %s now."), Window.ItemName(item), Own:Get(list).name))
		else
			SoT.Print(list) -- why not
		end
		Window:Refresh()
	end
	local function fill(root)
		root:CreateTitle(Window.ItemName(item))
		root:CreateButton(L("How to get it"), function()
			SoT.details:Toggle(item)
		end)
		local lists = Own:Lists()
		if #Own:Places(nil, item.id) == 0 then
			root:CreateButton(L("Can't be worn in a BiS slot"), function() end):SetEnabled(false)
			return
		end
		local to = root:CreateButton(L("Add to")) -- opens its own menu
		for _, list in ipairs(lists) do
			local places, there = Own:Places(list.uid, item.id)
			if there then
				to:CreateButton(string.format(L("%s (already on it)"), list.name), function() end):SetEnabled(false)
			end
			for _, place in ipairs(places) do
				to:CreateButton(list.name .. (place.replaces and " |cff888888" .. L("instead of") .. "|r " .. Window.ItemName(place.replaces) or ""), function()
					add(list.uid, place.key)
				end)
			end
		end
		if #lists < Own.MAX then
			to:CreateButton(L("New list"), function()
				add(nil)
			end)
		end
	end
	MenuUtil.CreateContextMenu(owner, function(_, root)
		fill(root)
		SoT.MenuFonts(root)
	end)
end

-- A row that is an item: row.item = { id, name, ... }. Hover: its tooltip,
-- shift-click: its link, right-click: onto an own list, click: how to get it
-- (Details.lua), or the row's own onPick. `iconX`: where the icon goes; row.name is the
-- caller's font string.
function Window.ItemRow(parent, width, height, iconX)
	local row = CreateFrame("Button", nil, parent)
	row:SetSize(width, height)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(height - 4, height - 4)
	row.icon:SetPoint("LEFT", iconX, 0)
	row.edges = {}
	for i, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local edge = row:CreateTexture(nil, "OVERLAY")
		edge:SetPoint(e[1], row.icon, e[1])
		edge:SetPoint(e[2], row.icon, e[2])
		if i <= 2 then
			edge:SetHeight(1)
		else
			edge:SetWidth(1)
		end
		edge:Hide()
		row.edges[i] = edge
	end
	-- And a check over the corner of what is worn (MarkHave).
	local size = math.floor((height - 4) * 0.85)
	row.check = row:CreateTexture(nil, "OVERLAY", nil, 1)
	row.check:SetSize(size, size)
	row.check:SetPoint("BOTTOMRIGHT", row.icon, 5, -4)
	row.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
	row.check:Hide()
	row:SetScript("OnEnter", showTooltip)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			if self.item and self.item.id then
				showMenu(self, self.item)
			end
		elseif self.item and self.item.id and IsModifiedClick("CHATLINK") then
			insertLink(self.item.id)
		elseif self.onPick then
			self.onPick(self)
		elseif self.item and self.item.id then
			SoT.details:Toggle(self.item)
		end
	end)
	return row
end

-- `count` of them below each other, hidden until filled: the icon, row.name and
-- row.side, a small text after it.
function Window.ItemRows(parent, count, x, y, width, height, nameWidth)
	local out = {}
	for i = 1, count do
		local row = Window.ItemRow(parent, width, height, 0)
		row:SetPoint("TOPLEFT", x, y - (i - 1) * height)
		row.name = Window.Text(row, "GameFontHighlight", nameWidth)
		row.name:SetPoint("LEFT", height + 2, 0)
		row.side = Window.Text(row, "GameFontDisableSmall", width - nameWidth - height - 10)
		row.side:SetPoint("LEFT", height + nameWidth + 8, 0)
		row:Hide()
		out[i] = row
	end
	return out
end

function Window.Heading(parent, label, x, y)
	local fs = Window.Text(parent, "GameFontNormal")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(label)
	return fs
end

-- The icon's border: where the character has the item (`known`: already looked
-- up), with a check on what is worn; nil: no border.
function Window.MarkHave(row, itemID, known)
	-- Where() goes through the bags: only for what the character has.
	local where = known or itemID and SoT.bis.Owned(itemID) and SoT.bis.Where(itemID)
	local color = where and Window.HAVE[where]
	row.have = where or nil
	row.check:SetShown(where == "equipped")
	for _, edge in ipairs(row.edges) do
		if color then
			edge:SetColorTexture(color[1], color[2], color[3], HAVE_ALPHA)
		end
		edge:SetShown(color ~= nil and color ~= false)
	end
end

-- The client's own name and quality once it knows the item; asked for here,
-- ITEM_DATA_LOAD_RESULT refreshes the window.
local asked = {}
function Window.FillItem(row, item)
	row.item = item
	local name, quality, icon, _
	if item.id then
		name, _, quality = C_Item.GetItemInfo(item.id)
		icon = C_Item.GetItemIconByID(item.id)
		if not name and not asked[item.id] then
			asked[item.id] = true
			pcall(C_Item.RequestLoadItemDataByID, item.id)
		end
	end
	local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
	Window.MarkHave(row, item.id)
	if row.name then -- none: just an icon
		row.name:SetText((color and color.hex or "|cffffffff") .. (name or item.name or "?") .. "|r")
	end
	row:Show()
end

-- A table of SoT_WebData; nil when the Companion hasn't brought it.
function Window.Web(key)
	local data = SoT_WebData
	local t = type(data) == "table" and data[key]
	return type(t) == "table" and t or nil
end

-- "just now", "5 min ago", "3 h ago", "2 days ago"
function Window.Ago(t)
	if type(t) ~= "number" then
		return L("never")
	end
	local s = math.max(time() - t, 0)
	if s < 60 then
		return L("just now")
	elseif s < 3600 then
		return string.format(L("%d min ago"), math.floor(s / 60))
	elseif s < 86400 then
		return string.format(L("%d h ago"), math.floor(s / 3600))
	end
	local days = math.floor(s / 86400)
	return days == 1 and L("1 day ago") or string.format(L("%d days ago"), days)
end

-- The window -----------------------------------------------------------------

function Window:Create()
	local frame = CreateFrame("Frame", "SoTFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(self.WIDTH, self.HEIGHT)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("HIGH")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()
	table.insert(UISpecialFrames, "SoTFrame") -- Esc closes it

	local title = frame.TitleText or (frame.TitleContainer and frame.TitleContainer.TitleText)
	if not title then
		title = Window.Text(frame)
		title:SetPoint("TOP", 0, -5)
	end
	title:SetText("Stalkers of Time")

	self.frame, self.buttons, self.panels = frame, {}, {}
	for i, key in ipairs(TAB_ORDER) do
		local b = Window.Tab(frame, 120, L(self.tabs[key].title), function()
			Window:Select(key)
		end)
		b:SetPoint("TOPLEFT", self.PAD + (i - 1) * 122, -27)
		self.buttons[key] = b
	end
	local rule = frame:CreateTexture(nil, "ARTWORK")
	rule:SetPoint("TOPLEFT", self.PAD, -53)
	rule:SetPoint("TOPRIGHT", -self.PAD, -53)
	rule:SetHeight(1)
	rule:SetColorTexture(1, 0.82, 0, 0.35)

	local footer = Window.Text(frame, "GameFontDisableSmall")
	footer:SetPoint("BOTTOMLEFT", self.PAD, 12)
	self.footer = footer

	-- Item names and icons that arrive later, bags and gear ("Have"), the
	-- guild roster (who is online): one refresh for all that come together.
	local pending = false
	frame:SetScript("OnEvent", function()
		if pending or not frame:IsShown() then
			return
		end
		pending = true
		local function refresh()
			if frame:IsShown() and IsMouseButtonDown() then
				C_Timer.After(0.2, refresh) -- not in the middle of a click
				return
			end
			pending = false
			if frame:IsShown() then
				Window:Refresh()
			end
		end
		C_Timer.After(0.2, refresh)
	end)
	for _, event in ipairs({ "ITEM_DATA_LOAD_RESULT", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED",
		"UNIT_INVENTORY_CHANGED", "GUILD_ROSTER_UPDATE", "GROUP_ROSTER_UPDATE" }) do
		pcall(frame.RegisterEvent, frame, event)
	end
end

function Window:Select(key)
	local tab = self.tabs[key]
	if not self.panels[key] then
		local panel = CreateFrame("Frame", nil, self.frame)
		panel:SetPoint("TOPLEFT", self.PAD, -62)
		panel:SetPoint("BOTTOMRIGHT", -self.PAD, 32)
		self.panels[key] = panel
		tab.panel = panel
		tab:Create(panel)
	end
	self.current = key
	for k, b in pairs(self.buttons) do
		b:SetActive(k == key)
	end
	for k, panel in pairs(self.panels) do
		panel:SetShown(k == key)
	end
	if tab.Open then
		tab:Open()
	end
	self:Refresh()
end

function Window:Refresh()
	local updated = type(SoT_WebData) == "table" and SoT_WebData.updatedAt
	self.footer:SetText(updated and L("From the website via SoT Companion: ") .. Window.Ago(updated)
		or L("Nothing from the website yet: open SoT Companion (get it at sot.sk/companion), then /reload."))
	self.tabs[self.current]:Refresh()
	SoT.details:Refresh()
	SoT.Fonts(self.frame)
end

function Window:Show(key)
	local first = not self.frame
	if first then
		self:Create()
	end
	self.frame:Show()
	self:Select(key or self.current or TAB_ORDER[1])
	if first then
		C_Timer.After(0.5, function()
			SoT.Redraw(self.frame)
		end)
	end
end

-- The same tab again closes it.
function Window:Toggle(key)
	if self.frame and self.frame:IsShown() and (not key or key == self.current) then
		self.frame:Hide()
	else
		self:Show(key)
	end
end

SoT.commands.me = function()
	Window:Toggle("me")
end
SoT.commands.guild = function()
	Window:Toggle("raids")
end
SoT.commands.settings = function()
	Window:Toggle("settings")
end

-- The minimap's addon list (## AddonCompartmentFunc).
function SoT_OnAddonCompartmentClick()
	Window:Toggle()
end
