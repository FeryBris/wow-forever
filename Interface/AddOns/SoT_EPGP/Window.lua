-- The SoT window: tabs Raids | Loot | EPGP | Attendance | Logs | Settings | Help (TabRaids.lua,
-- TabLoot.lua, TabEPGP.lua, TabAttendance.lua, TabLogs.lua,
-- TabSettings.lua, TabHelp.lua). /sot, SoTEPGP_Open(tab).
-- The raids come from SoT (Raid\, a dependency), so every tab is always there.
--
-- AceGUI-3.0 (Frame, TabGroup) and lib-st come with RCLootCouncil. Each tab
-- builds its own frames once, on a holder that is moved into the tab group
-- while shown and taken back out after: AceGUI recycles its frames, and
-- anything left on one would show up in another addon's window.

local _, ns = ...
local L = _G.SoT.L

local AceGUI = LibStub("AceGUI-3.0")

local Window = {}
ns.Window = Window

Window.WIDTH = 1100
Window.HEIGHT = 600

local TAB_ORDER = { "raids", "loot", "epgp", "attendance", "logs", "settings", "help" }
local TAB_TITLES = { raids = L("Raids"), loot = L("Loot"), epgp = "EPGP", attendance = L("Attendance"), logs = L("Logs"), settings = L("Settings"), help = L("Help") }
-- ns.Tabs[key] = { Holder = fn() -> frame, Refresh = fn(), Status = fn() -> text }
ns.Tabs = ns.Tabs or {}

local function detach(key)
	local tab = key and ns.Tabs[key]
	if tab and tab.holder then
		tab.holder:Hide()
		tab.holder:SetParent(nil)
		tab.holder:ClearAllPoints()
	end
end

function Window:Select(key)
	local tab = ns.Tabs[key]
	if not tab or not self.tabs then
		return
	end
	detach(self.current)
	self.current = key
	ns.db.window = ns.db.window or {}
	ns.db.window.tab = key
	local holder = tab:Holder()
	tab.holder = holder
	holder:SetParent(self.tabs.content)
	holder:ClearAllPoints()
	holder:SetAllPoints(self.tabs.content)
	-- The table spans the tab, also when the window is resized.
	holder:SetScript("OnSizeChanged", function(_, width, height)
		ns.FitTable(tab, width, height)
	end)
	holder:Show()
	self:Refresh()
	-- The tab group lays itself out a frame later the first time: fit again.
	C_Timer.After(0, function()
		Window:Fit()
		Window:Fonts()
	end)
end

-- Fits the shown tab's tables to the tab (ns.FitTable does nothing when
-- the size hasn't changed).
function Window:Fit()
	if not self.tabs or not self.current then
		return
	end
	local tab = ns.Tabs[self.current]
	local content = self.tabs.content
	ns.FitTable(tab, content:GetWidth(), content:GetHeight())
end

function Window:Refresh()
	if not self.frame or not self.current then
		return
	end
	local tab = ns.Tabs[self.current]
	self:Fit()
	tab:Refresh()
	self:UpdateStatus()
	self:Fonts()
end

-- AceGUI's Close button in Czech; the frame is shared by every addon: `undo`
-- (SoT.FontsBack) gives the text back.
function ns.CloseText(frame, undo)
	for _, child in ipairs(_G.SoT.language == "cs" and { frame:GetChildren() } or {}) do
		if child:IsObjectType("Button") and child:GetText() == CLOSE then
			child:SetText(L("Close"))
			undo[#undo + 1] = function()
				child:SetText(CLOSE)
			end
		end
	end
end

-- In Czech, our font on all of it (SoT\Locale.lua). AceGUI hands the frame and
-- its tabs to other addons later: taken back when the window closes.
local fontsBack = {}
function Window:Fonts()
	if self.frame then
		ns.CloseText(self.frame.frame, fontsBack)
		_G.SoT.Fonts(self.frame.frame, fontsBack)
	end
end

-- Only the status line (the sync ticker: "5 min ago", waiting messages).
function Window:UpdateStatus()
	if not self.frame or not self.current then
		return
	end
	local tab = ns.Tabs[self.current]
	self.frame:SetStatusText(tab.Status and tab:Status() or "")
end

-- AceGUI's windows are see-through: our own dark behind the council's and the
-- EPGP settings' (owner, 2026-12-20). The frames go to other addons later, so
-- it's hidden with the window.
local darks = {}
function ns.Darken(frame)
	local dark = darks[frame]
	if not dark then
		dark = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
		dark:SetPoint("TOPLEFT", 8, -8)
		dark:SetPoint("BOTTOMRIGHT", -8, 8)
		dark:SetColorTexture(0.04, 0.04, 0.04, 0.95)
		darks[frame] = dark
		frame:HookScript("OnHide", function()
			dark:Hide()
		end)
	end
	dark:Show()
end

function Window:Show(key)
	key = key or (ns.db.window and ns.db.window.tab) or "epgp"
	if self.frame then
		self.tabs:SelectTab(key)
		return
	end
	local frame = AceGUI:Create("Frame")
	-- AceGUI's FULLSCREEN_DIALOG would cover menus and popups (End raid,
	-- Undo...); AceGUI sets it again for the next window it hands out.
	frame.frame:SetFrameStrata("HIGH")
	ns.Darken(frame.frame)
	frame:SetTitle("Stalkers of Time")
	frame:SetLayout("Fill")
	-- Size and position are kept (AceGUI saves them in the status table
	-- when the window is moved or resized).
	ns.db.window = ns.db.window or {}
	ns.db.window.frame = ns.db.window.frame or {}
	frame:SetStatusTable(ns.db.window.frame)
	if not ns.db.window.frame.width then
		frame:SetWidth(self.WIDTH)
		frame:SetHeight(self.HEIGHT)
	end
	frame:SetCallback("OnClose", function(widget)
		_G.SoT.FontsBack(fontsBack)
		detach(Window.current)
		Window.frame, Window.tabs, Window.current = nil, nil, nil
		AceGUI:Release(widget)
	end)

	local tabs = AceGUI:Create("TabGroup")
	local list = {}
	for _, k in ipairs(TAB_ORDER) do
		list[#list + 1] = { value = k, text = TAB_TITLES[k] }
	end
	tabs:SetTabs(list)
	tabs:SetLayout("Fill")
	tabs:SetCallback("OnGroupSelected", function(_, _, group)
		Window:Select(group)
	end)
	frame:AddChild(tabs)

	self.frame, self.tabs = frame, tabs
	tabs:SelectTab(key)
end

function Window:Toggle(key)
	if self.frame and (not key or key == self.current) then
		self.frame:Hide()
	else
		self:Show(key)
	end
end

-- For the other parts.
function SoTEPGP_Open(key)
	Window:Show(key)
end

ns.OnChange(function()
	Window:Refresh()
end)

-- New members and leavers show without waiting for a ledger change.
local events = CreateFrame("Frame")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:SetScript("OnEvent", function()
	Window:Refresh()
end)

-- Shared widgets for the tabs -----------------------------------------------

-- Sizes a lib-st table: its frame width (the columns keep their shares;
-- lib-st's frame is the columns' sum + 33: scroll bar, borders) and as many
-- rows as fit in height (lib-st's frame is rows x rowHeight + 10).
function ns.FitST(st, width, height)
	if not st or not width or width < 150 then
		return
	end
	if height and height > 60 then
		local rows = math.max(math.floor((height - 10) / st.rowHeight), 3)
		if rows ~= st.displayRows then
			-- Rows lib-st adds get only the last RegisterEvents' events: give
			-- them the defaults too (hover highlight...) - a handler returning
			-- false runs lib-st's default.
			if st.events and st.events ~= st.DefaultEvents then
				for event in pairs(st.DefaultEvents) do
					if not st.events[event] then
						st.events[event] = function()
							return false
						end
					end
				end
			end
			st:SetDisplayRows(rows, st.rowHeight)
		end
	end
	local base = 0
	for _, col in ipairs(st.cols) do
		col.baseWidth = col.baseWidth or col.width
		base = base + col.baseWidth
	end
	local available = math.floor(width) - 33
	if st.fitWidth == available then
		return
	end
	st.fitWidth = available
	local used = 0
	for i, col in ipairs(st.cols) do
		col.width = i == #st.cols and (available - used) or math.floor(col.baseWidth * available / base)
		used = used + col.width
	end
	st:SetDisplayCols(st.cols)
	ns.Window:Fonts()
end

-- A tab's table over the whole tab: from tab.TOP (the table's top, from the
-- tab's top) to tab.BOTTOM (kept for controls). A tab with tab:Fit lays
-- out its own tables.
function ns.FitTable(tab, width, height)
	if not tab or not width or not height then
		return
	end
	if tab.Fit then
		tab:Fit(width, height)
	else
		ns.FitST(tab.st, width, height - (tab.TOP or 50) - (tab.BOTTOM or 0))
	end
end

function ns.EditBox(parent, width, label)
	local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	box:SetSize(width, 20)
	box:SetAutoFocus(false)
	box:SetScript("OnEscapePressed", box.ClearFocus)
	box:SetScript("OnEnterPressed", box.ClearFocus)
	box.label = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	box.label:SetPoint("BOTTOMLEFT", box, "TOPLEFT", -4, 2)
	box.label:SetText(label)
	return box
end

-- Tab moves to the next box, Shift-Tab to the previous one (round).
function ns.TabOrder(...)
	local boxes = { ... }
	for i, box in ipairs(boxes) do
		box:SetScript("OnTabPressed", function(self)
			local step = IsShiftKeyDown() and -1 or 1
			local nextBox = boxes[(i - 1 + step) % #boxes + 1]
			self:ClearFocus()
			nextBox:SetFocus()
			nextBox:HighlightText()
		end)
	end
end

-- Dialogs for the right-click menus ----------------------------------------

StaticPopupDialogs.SOTEPGP_PROMPT = {
	text = "%s",
	button1 = ACCEPT,
	button2 = CANCEL,
	hasEditBox = true,
	OnShow = function(self, data)
		local box = self.editBox or self.EditBox
		box:SetText(data and data.default or "")
		box:HighlightText()
	end,
	OnAccept = function(self, data)
		local box = self.editBox or self.EditBox
		data.apply(box:GetText())
	end,
	EditBoxOnEnterPressed = function(self, data)
		data.apply(self:GetText())
		self:GetParent():Hide()
	end,
	EditBoxOnEscapePressed = function(self)
		self:GetParent():Hide()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

StaticPopupDialogs.SOTEPGP_CONFIRM = {
	text = "%s",
	button1 = YES,
	button2 = NO,
	OnAccept = function(_, data)
		data.apply()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

-- apply(text) on Accept / Enter.
function ns.Prompt(text, default, apply)
	StaticPopup_Show("SOTEPGP_PROMPT", text, nil, { default = default, apply = apply })
end

function ns.Confirm(text, apply)
	StaticPopup_Show("SOTEPGP_CONFIRM", text, nil, { apply = apply })
end

-- A right-click menu above the SoT window. build(root) fills it.
function ns.Menu(owner, build)
	local menu = MenuUtil.CreateContextMenu(owner, function(_, root)
		build(root)
		_G.SoT.MenuFonts(root)
	end)
	if menu and menu.SetFrameStrata then
		menu:SetFrameStrata("TOOLTIP")
	end
end

-- Item boxes: shift-clicking an item (bags, loot, chat links) while one has
-- focus puts the item's link in. The client inserts links with
-- ChatFrameUtil.InsertLink (as AceGUI's EditBox hooks it on Forever);
-- ChatEdit_InsertLink on older clients.
local itemBoxes = {}

local function insertLink(link)
	if type(link) ~= "string" or not link:find("|Hitem:") then
		return
	end
	for _, box in ipairs(itemBoxes) do
		if box:HasFocus() then
			box:SetText(link)
			box:SetCursorPosition(0)
		end
	end
end

if ChatFrameUtil and ChatFrameUtil.InsertLink then
	hooksecurefunc(ChatFrameUtil, "InsertLink", insertLink)
elseif ChatEdit_InsertLink then
	hooksecurefunc("ChatEdit_InsertLink", insertLink)
end

-- An item box: shift-click an item into it, or type its id. With raid()
-- (and boss()), its list is that boss's loot from the Dungeon Journal addon
-- (every boss of the raid when no boss is picked); picking one puts the
-- item's link in the box.
local function itemLink(item)
	local color = ITEM_QUALITY_COLORS and item.quality and ITEM_QUALITY_COLORS[item.quality]
	local hex = color and color.hex or "|cffffffff"
	return string.format("%s|Hitem:%d::::::::::::::|h[%s]|h|r", hex, item.id, item.name)
end

function ns.ItemBox(parent, width, label, raid, boss)
	local box
	if raid then
		box = ns.ListBox(parent, width, label, function()
			local groups = {}
			for _, group in ipairs(SoTRaid_KnownLoot and SoTRaid_KnownLoot(raid(), boss and boss()) or {}) do
				local items = {}
				for _, item in ipairs(group.items) do
					if C_Item and C_Item.RequestLoadItemDataByID then
						pcall(C_Item.RequestLoadItemDataByID, item.id) -- tooltips and prices load meanwhile
					end
					local link = itemLink(item)
					items[#items + 1] = {
						value = link,
						text = link:gsub("|H.-|h(.-)|h", "%1") .. (item.slot and ("  |cff888888" .. item.slot .. "|r") or ""),
					}
				end
				groups[#groups + 1] = { title = group.boss, items = items }
			end
			return groups
		end, L("No loot for this raid in the Dungeon Journal addon"))
	else
		box = ns.EditBox(parent, width, label)
	end
	itemBoxes[#itemBoxes + 1] = box
	return box
end

-- A box with a list: still typed in, plus an arrow inside it with a list
-- to pick from. groups() returns { { title = "...", items = { { value,
-- text } } } }; what's typed filters the list, unless it is a whole value
-- (picked before) - then everything shows.
function ns.ListBox(parent, width, label, groups, empty)
	local box = ns.EditBox(parent, width, label)
	box:SetTextInsets(0, 18, 0, 0)
	local arrow = CreateFrame("Button", nil, box)
	arrow:SetSize(18, 18)
	arrow:SetPoint("RIGHT", box, "RIGHT", 2, 0)
	arrow:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
	arrow:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
	arrow:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	arrow:SetScript("OnClick", function(self)
		local all = groups()
		local typed = box:GetText():match("^%s*(.-)%s*$")
		local filter = typed:lower()
		for _, group in ipairs(all) do
			for _, item in ipairs(group.items) do
				if item.value:lower() == filter then
					filter = ""
				end
			end
		end
		local function pick(match)
			local out, count = {}, 0
			for _, group in ipairs(all) do
				local items = {}
				for _, item in ipairs(group.items) do
					if match == "" or item.value:lower():find(match, 1, true) then
						items[#items + 1] = item
					end
				end
				if #items > 0 then
					out[#out + 1] = { title = group.title, items = items }
					count = count + #items
				end
			end
			return out, count
		end
		local shown, count = pick(filter)
		if count == 0 then
			shown, count = pick("") -- nothing matches what's typed: everything
		end
		local menu = MenuUtil.CreateContextMenu(self, function(_, root)
			root:SetScrollMode(400)
			if count == 0 then
				root:CreateTitle(empty or L("Nothing to pick yet"))
			end
			for i, group in ipairs(shown) do
				if group.title then
					if i > 1 then
						root:CreateDivider()
					end
					root:CreateTitle(group.title)
				end
				for _, item in ipairs(group.items) do
					root:CreateButton(item.text or item.value, function()
						box:SetText(item.value)
						box:SetFocus()
						box:SetCursorPosition(#item.value)
					end)
				end
			end
			_G.SoT.MenuFonts(root)
		end)
		if menu and menu.SetFrameStrata then
			menu:SetFrameStrata("TOOLTIP")
		end
	end)
	box.arrow = arrow
	return box
end

-- A name box: the guild's max level members, in class colours.
function ns.NameBox(parent, width, label)
	return ns.ListBox(parent, width, label, function()
		local roster = ns.GuildRoster()
		local maxLevel = ns.MaxLevel()
		local names = {}
		for name, member in pairs(roster) do
			if member.level == maxLevel then
				names[#names + 1] = name
			end
		end
		table.sort(names)
		local items = {}
		for _, name in ipairs(names) do
			local c = ns.ClassColor(roster[name].classFile)
			items[#items + 1] = {
				value = name,
				text = c and string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, name) or name,
			}
		end
		return { { items = items } }
	end, L("No max level guild members"))
end

local function plain(list)
	local items = {}
	for _, value in ipairs(list or {}) do
		items[#items + 1] = { value = value }
	end
	return items
end

-- Raid names SoTRaid knows (raids it recorded, the Dungeon Journal's raids).
function ns.RaidBox(parent, width, label)
	return ns.ListBox(parent, width, label, function()
		return { { items = plain(SoTRaid_KnownRaids and SoTRaid_KnownRaids()) } }
	end, L("No raids known yet (they're learned as raids are recorded, and come from the Dungeon Journal addon)"))
end

-- Bosses SoTRaid knows: raid() names the raid whose bosses come first.
function ns.BossBox(parent, width, label, raid)
	return ns.ListBox(parent, width, label, function()
		if not SoTRaid_KnownBosses then
			return {}
		end
		local zone = raid and raid()
		local mine, others = SoTRaid_KnownBosses(zone)
		local groups = {}
		if #mine > 0 then
			groups[#groups + 1] = { title = zone, items = plain(mine) }
		end
		if #others > 0 then
			groups[#groups + 1] = { title = #mine > 0 and L("Other raids") or nil, items = plain(others) }
		end
		return groups
	end, L("No bosses known yet (they're learned from kills, and come from the Dungeon Journal addon)"))
end

function ns.Button(parent, text, width)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	return b
end

function ns.CheckBox(parent, label, checked, onChange)
	local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	box:SetSize(24, 24)
	box:SetChecked(checked)
	box.label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	box.label:SetPoint("LEFT", box, "RIGHT", 2, 0)
	box.label:SetText(label)
	box:SetScript("OnClick", function(self)
		onChange(self:GetChecked() and true or false)
	end)
	return box
end

-- Shows an item's tooltip while a table cell with a link is hovered.
function ns.LinkTooltip(cellFrame, link)
	if link and link:find("|H") then
		GameTooltip:SetOwner(cellFrame, "ANCHOR_RIGHT")
		GameTooltip:SetHyperlink(link:match("|H(.-)|h"))
		GameTooltip:Show()
	end
end

-- Guild members by short name: { classFile, rankName, rankIndex, level };
-- secret values left out. GetGuildRosterInfo: name, rankName, rankIndex,
-- level, ..., classFile (11th) - measured by SoTGuildSync.
function ns.GuildRoster()
	local roster = {}
	for i = 1, GetNumGuildMembers() or 0 do
		local member, rankName, rankIndex, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
		if member and not ns.IsSecret(member) then
			local entry = {}
			if not ns.IsSecret(level) then
				entry.level = level
			end
			if not ns.IsSecret(classFile) then
				entry.classFile = classFile
			end
			if not ns.IsSecret(rankName, rankIndex) then
				entry.rankName, entry.rankIndex = rankName, rankIndex
			end
			roster[ns.ShortName(member)] = entry
		end
	end
	return roster
end

ns.GREY = { r = 0.55, g = 0.55, b = 0.55, a = 1 }

function ns.ClassColor(classFile)
	local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
	return color and { r = color.r, g = color.g, b = color.b, a = 1 } or nil
end
