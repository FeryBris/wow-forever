-- My character: EP / GP and recent loot (the website's), how far its BiS
-- list is and what's missing, and when the addon last saved the character.

local _, SoT = ...
local Window, Bis = SoT.window, SoT.bis

local Me = { title = "My character" }
Window.tabs.me = Me

local LEFT, RIGHT = 440, 460 -- the left column's width; where the right one starts
local ROW = 24
local MISSING, LOOT = 14, 10

local function heading(panel, label, x, y)
	local fs = Window.Text(panel, "GameFontNormal")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(label)
	return fs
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
	self.missing = rows(panel, MISSING, 0, -92, LEFT - 10, 200)
	self.bisText = Window.Text(panel, "GameFontDisable", LEFT - 10)
	self.bisText:SetPoint("TOPLEFT", 0, -94)
	self.bisText:SetWordWrap(true)
	Window.Button(panel, 110, "Whole list", function()
		Window:Select("bis")
	end):SetPoint("BOTTOMLEFT", 0, 4)
	self.more = Window.Text(panel, "GameFontDisableSmall")
	self.more:SetPoint("BOTTOMLEFT", 118, 9)

	heading(panel, "My recent loot", RIGHT, -54)
	self.loot = rows(panel, LOOT, RIGHT, -76, 410, 210)
	self.lootText = Window.Text(panel, "GameFontDisable")
	self.lootText:SetPoint("TOPLEFT", RIGHT, -78)
	self.lootText:SetText("No loot yet.")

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
	local list = Bis:MyList()
	for _, row in ipairs(self.missing) do
		row:Hide()
	end
	self.more:SetText("")
	if not list then
		self.bisTitle:SetText("BiS")
		self.bar:Hide()
		self.bisText:SetText(Window.Web("bisLists") and "No list for this character yet. Pick one on the website's My page."
			or "No BiS lists from the website yet.")
		return
	end
	local have, missing = 0, {}
	for _, item in ipairs(list.items) do
		local status = Bis:Mine(item.id)
		if status == "has" then
			have = have + 1
		else
			missing[#missing + 1] = { item = item, token = status == "token" }
		end
	end
	self.bisTitle:SetText(string.format("BiS - %s: %d of %d", list.spec, have, #list.items))
	self.bar:SetMinMaxValues(0, math.max(#list.items, 1))
	self.bar:SetValue(have)
	self.bar:Show()
	self.bisText:SetText(#missing == 0 and "You have the whole list." or "")
	for i = 1, math.min(#missing, MISSING) do
		local row, m = self.missing[i], missing[i]
		Window.FillItem(row, m.item)
		row.side:SetText(m.token and "|cffff9919token won|r" or Window.From(m.item))
	end
	if #missing > MISSING then
		self.more:SetText("+" .. (#missing - MISSING) .. " more missing")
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
		or "|cff888888EP / GP: link this character to your account on the website.|r")

	self:RefreshBis()

	local loot = Window.Web("myLoot") or {}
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
