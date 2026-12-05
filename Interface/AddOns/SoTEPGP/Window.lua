-- The SoT window: tabs Raids | Loot | EPGP | Attendance | Logs (TabRaids.lua,
-- TabLoot.lua, TabEPGP.lua, TabAttendance.lua, TabLogs.lua). /sotepgp, /sotraid show, SoTEPGP_Open(tab).
--
-- AceGUI-3.0 (Frame, TabGroup) and lib-st come with RCLootCouncil. Each tab
-- builds its own frames once, on a holder that is moved into the tab group
-- while shown and taken back out after: AceGUI recycles its frames, and
-- anything left on one would show up in another addon's window.

local _, ns = ...

local AceGUI = LibStub("AceGUI-3.0")

local Window = {}
ns.Window = Window

Window.WIDTH = 920
Window.HEIGHT = 600

local TAB_ORDER = { "raids", "loot", "epgp", "attendance", "logs" }
local TAB_TITLES = { raids = "Raids", loot = "Loot", epgp = "EPGP", attendance = "Attendance", logs = "Logs" }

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
	holder:Show()
	self:Refresh()
end

function Window:Refresh()
	if not self.frame or not self.current then
		return
	end
	local tab = ns.Tabs[self.current]
	tab:Refresh()
	self.frame:SetStatusText(tab.Status and tab:Status() or "")
end

function Window:Show(key)
	key = key or (ns.db.window and ns.db.window.tab) or "epgp"
	if self.frame then
		self.tabs:SelectTab(key)
		return
	end
	local frame = AceGUI:Create("Frame")
	frame:SetTitle("Stalkers of Time")
	frame:SetLayout("Fill")
	frame:SetWidth(self.WIDTH)
	frame:SetHeight(self.HEIGHT)
	frame:SetCallback("OnClose", function(widget)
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

-- For SoTRaid's /sotraid show.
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
