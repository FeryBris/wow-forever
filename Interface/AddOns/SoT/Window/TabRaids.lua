-- Guild: on the left the player's EPGP, recent loot, the coming raids with
-- their answer, and when the addon last saved the character; on the right, to
-- scroll, what one of the buttons opens: the EPGP history, all the loot, or who
-- signed up for the raid on now or within a day, by role, with the invite
-- button (/sot raid invite, Raid\Invite.lua).
--
-- SoT_WebData: myEpgp[name] = { ep, gp, pr, of = whose: an alt has its main's },
-- epgpHistory[of] = { { at, ep, gp, reason, boss, id, name } }, newest first;
-- myLoot = { { character, id, name, at } }; raids (coming), raid (signups).

local _, SoT = ...
local L = SoT.L
local Window, Bis = SoT.window, SoT.bis

local Raids = { title = "Guild" }
Window.tabs.raids = Raids

local LEFT, RIGHT = 500, 530 -- the left column's width; where the right one starts
local RIGHT_WIDTH = Window.WIDTH - 2 * Window.PAD - RIGHT - 24 -- 24: the scroll bar
local ROW = 22
local LOOT, COMING = 5, 5
local ICON = 190 -- where a right row's icon is; its name after it
local HALF = math.floor(RIGHT_WIDTH / 2)
-- As in SoT_EPGP's standings (TabEPGP.lua).
local EP_COLOR, GP_COLOR, PR_COLOR, NEGATIVE = "|cff4de64d", "|cffff8c33", "|cffffd100", "|cffff4d4d"
local ANSWER = {
	signed = { "|cff1eff00", "signed up" },
	late = { "|cffffd100", "late" },
	tentative = { "|cffffd100", "tentative" },
	bench = { "|cff888888", "bench" },
	absence = { "|cffff4040", "not coming" },
}

local function answer(key)
	local known = ANSWER[key]
	return known and known[1] .. L(known[2]) .. "|r" or key
end

local function amount(format, value, color)
	if not value then
		return "|cff888888-|r"
	end
	return (value < 0 and NEGATIVE or color) .. string.format(format, value) .. "|r"
end

local function day(t)
	return type(t) == "number" and date("%d.%m.%Y", t) or ""
end

local function when(t)
	return type(t) == "number" and SoT.Date("%a %d.%m. %H:%M", t) or "?"
end

local function opens(panel, label, view, y)
	Raids.buttons[view] = Window.Button(panel, 110, label, function()
		Raids:OpenView(view)
	end)
	Raids.buttons[view]:SetPoint("TOPRIGHT", panel, "TOPLEFT", LEFT, y)
end

function Raids:Create(panel)
	self.buttons = {}
	Window.Heading(panel, "EPGP", 0, -4)
	opens(panel, L("History"), "history", 0)
	self.standing = {}
	for i, label in ipairs({ "EP", "GP", "PR" }) do
		local x = (i - 1) * 90
		local head = Window.Text(panel, "GameFontDisableSmall")
		head:SetPoint("TOPLEFT", x, -26)
		head:SetText(label)
		local value = Window.Text(panel, "GameFontHighlight")
		value:SetPoint("TOPLEFT", x, -46)
		self.standing[i] = { head = head, value = value }
	end
	local rule = panel:CreateTexture(nil, "ARTWORK")
	rule:SetPoint("TOPLEFT", 0, -41)
	rule:SetSize(270, 1)
	rule:SetColorTexture(1, 0.82, 0, 0.2)
	self.standingRule = rule
	self.standingText = Window.Text(panel, "GameFontDisable", LEFT)
	self.standingText:SetPoint("TOPLEFT", 0, -28)

	Window.Heading(panel, L("My recent loot"), 0, -84)
	opens(panel, L("All loot"), "loot", -80)
	self.loot = Window.ItemRows(panel, LOOT, 0, -106, LEFT, ROW, 270)
	self.lootText = Window.Text(panel, "GameFontDisable")
	self.lootText:SetPoint("TOPLEFT", 0, -108)

	Window.Heading(panel, L("Coming raids"), 0, -236)
	opens(panel, L("Signups"), "signups", -232)
	self.coming = {}
	for i = 1, COMING do
		local line = {}
		for j, c in ipairs({ { 0, 116 }, { 120, 180 }, { 304, 66 }, { 374, LEFT - 374 } }) do
			line[j] = Window.Text(panel, "GameFontHighlightSmall", c[2])
			line[j]:SetPoint("TOPLEFT", c[1], -260 - (i - 1) * 20)
		end
		self.coming[i] = line
	end

	Window.Heading(panel, L("Your character on the website"), 0, -380)
	self.saved = Window.Text(panel, "GameFontHighlightSmall", LEFT)
	self.saved:SetPoint("TOPLEFT", 0, -400)
	self.saved:SetWordWrap(true)
	Window.Button(panel, 110, L("Save now"), function()
		SoT.chars.commands.export()
		Window:Refresh()
	end):SetPoint("TOPLEFT", 0, -422)

	local line = panel:CreateTexture(nil, "ARTWORK")
	line:SetPoint("TOPLEFT", RIGHT - 15, 0)
	line:SetPoint("BOTTOMLEFT", RIGHT - 15, 0)
	line:SetWidth(1)
	line:SetColorTexture(1, 0.82, 0, 0.2)
	self.viewTitle = Window.Text(panel, "GameFontNormal", RIGHT_WIDTH - 150)
	self.viewTitle:SetPoint("TOPLEFT", RIGHT, -4)
	self.invite = Window.Button(panel, 140, L("Invite signups"), function()
		SoT.raid.Invite:Run("")
	end)
	self.invite:SetPoint("TOPRIGHT", 0, 0)
	self.viewText = Window.Text(panel, "GameFontDisable", RIGHT_WIDTH)
	self.viewText:SetPoint("TOPLEFT", RIGHT, -30)
	local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
	scroll.scrollBarHideable = true -- none when everything fits
	scroll:SetPoint("TOPLEFT", RIGHT, -28)
	scroll:SetPoint("BOTTOMRIGHT", -24, 0)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(RIGHT_WIDTH, 1)
	scroll:SetScrollChild(content)
	self.scroll, self.content, self.lines = scroll, content, {}
end

function Raids:Open()
	-- Who is online; GUILD_ROSTER_UPDATE refreshes the window.
	if C_GuildInfo and C_GuildInfo.GuildRoster then
		pcall(C_GuildInfo.GuildRoster)
	end
end

-- The left side ---------------------------------------------------------------

local function player()
	return SoT.raid.UnitFullName("player") or "?"
end

function Raids:RefreshStanding()
	local epgp = Window.Web("myEpgp")
	local s = epgp and epgp[player()]
	s = type(s) == "table" and s or nil
	local amounts = s and { amount("%d", s.ep or 0, EP_COLOR), amount("%d", s.gp or 0, GP_COLOR), amount("%.2f", s.pr, PR_COLOR) }
	for column, cell in ipairs(self.standing) do
		cell.head:SetShown(s ~= nil)
		cell.value:SetShown(s ~= nil)
		cell.value:SetText(amounts and amounts[column] or "")
	end
	self.standingRule:SetShown(s ~= nil)
	self.standingText:SetText(s and "" or epgp and L("Link this character to your account on the website.") or L("Not here yet: SoT Companion brings it from the website."))
end

function Raids:RefreshLoot()
	local loot = Window.Web("myLoot")
	self.lootText:SetText(loot and L("No loot yet.") or L("Not here yet: SoT Companion brings it from the website."))
	loot = loot or {}
	for i, row in ipairs(self.loot) do
		local item = loot[i]
		if item then
			Window.FillItem(row, item)
			row.side:SetText(day(item.at) .. (item.character ~= player() and item.character and ("  " .. item.character) or ""))
		else
			row.item = nil
			row:Hide()
		end
	end
	self.lootText:SetShown(#loot == 0)
end

function Raids:RefreshSaved()
	local saved = SoTDB.chars and SoTDB.chars.characters and SoTDB.chars.characters[player()]
	self.saved:SetText(saved and L("Saved ") .. Window.Ago(saved.updatedAt) or L("Not saved yet"))
end

function Raids:RefreshComing()
	local raids = Window.Web("raids")
	local empty = raids and L("No raid planned.") or L("Not here yet: SoT Companion brings it from the website.")
	raids = raids or {}
	for i, line in ipairs(self.coming) do
		local raid = raids[i]
		if raid then
			line[1]:SetText(when(raid.startsAt))
			line[2]:SetText((raid.title or raid.instance or "Raid")
				.. (raid.instance and raid.instance ~= raid.title and ("  |cff888888" .. raid.instance .. "|r") or ""))
			line[3]:SetText(string.format(L("%d coming"), raid.coming or 0))
			line[4]:SetText((raid.answer and answer(raid.answer) or "|cffff9919" .. L("no answer yet") .. "|r"))
		else
			for j, fs in ipairs(line) do
				fs:SetText(i == 1 and j == 2 and empty or "")
			end
		end
	end
end

-- The right side --------------------------------------------------------------

-- A line of it: { item, a, b, text } - an item's name and tooltip or a text
-- where the items are, two small columns before; or { left, right }, halves.
function Raids:Line(i)
	local row = self.lines[i]
	if row then
		return row
	end
	row = Window.ItemRow(self.content, RIGHT_WIDTH, ROW, ICON)
	row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
	local function text(x, width)
		local fs = Window.Text(row, "GameFontHighlightSmall", width)
		fs:SetPoint("LEFT", x, 0)
		return fs
	end
	row.name = text(ICON + ROW + 2, RIGHT_WIDTH - ICON - ROW - 2)
	row.a, row.b = text(2, 76), text(80, ICON - 84)
	row.text = text(ICON, RIGHT_WIDTH - ICON)
	row.left, row.right = text(2, HALF - 8), text(HALF, HALF - 8)
	self.lines[i] = row
	return row
end

function Raids:FillLine(row, line)
	if line.item then
		Window.FillItem(row, line.item)
	else
		row.item = nil
		row.name:SetText("")
		Window.MarkHave(row)
		row:Show()
	end
	row.icon:SetShown(line.item ~= nil)
	for _, key in ipairs({ "a", "b", "text", "left", "right" }) do
		row[key]:SetText(line[key] or "")
	end
end

-- Each view: its title, lines, and what to say when there are none.
local VIEWS = {}

function VIEWS.history()
	local epgp, history = Window.Web("myEpgp"), Window.Web("epgpHistory")
	local of = epgp and epgp[player()] and epgp[player()].of or player()
	local lines = {}
	for _, entry in ipairs(history and history[of] or {}) do
		local amounts = {}
		if entry.ep then
			amounts[#amounts + 1] = amount("%+d EP", entry.ep, EP_COLOR)
		end
		if entry.gp then
			amounts[#amounts + 1] = amount("%+d GP", entry.gp, GP_COLOR)
		end
		local reason, boss = entry.reason or "", entry.boss
		lines[#lines + 1] = {
			a = "|cff888888" .. day(entry.at) .. "|r",
			b = table.concat(amounts, " "),
			item = entry.id and { id = entry.id, name = entry.name, note = reason } or nil,
			text = not entry.id and (boss and not reason:find(boss, 1, true) and boss .. "  |cff888888" .. reason .. "|r" or reason) or nil,
		}
	end
	return L("EPGP history") .. (of ~= player() and ": " .. of or ""), lines, history and L("Nothing yet.") or L("Not here yet: SoT Companion brings it from the website.")
end

function VIEWS.loot()
	local loot = Window.Web("myLoot")
	local lines = {}
	for _, item in ipairs(loot or {}) do
		lines[#lines + 1] = { a = "|cff888888" .. day(item.at) .. "|r", b = item.character,
			item = item.id and item or nil, text = not item.id and item.name or nil }
	end
	return L("All loot of your characters"), lines, loot and L("No loot yet.") or L("Not here yet: SoT Companion brings it from the website.")
end

-- The roles in two halves: tanks and healers, damage and who isn't coming.
function VIEWS.signups()
	local raid = SoT.raid.Invite:Raid()
	local present = raid and SoT.raid.Invite:InGroup() or {}
	local roster = raid and SoT.raid.Invite:Roster() or {}
	local byColumn = { Tank = {}, Healer = {}, Damage = {}, other = {} }
	for _, signup in ipairs(raid and raid.signups or {}) do
		if type(signup.name) == "string" then
			local key = not signup.coming and "other" or (signup.role == "Tank" or signup.role == "Healer") and signup.role or "Damage"
			local name = SoT.raid.CanonicalName(signup.name) or signup.name
			local here = roster[name]
			local state = present[name] and "  |cff1eff00" .. L("here") .. "|r" or here and not here.online and "  |cff888888" .. L("offline") .. "|r" or ""
			if key == "other" then
				state = "  |cff888888" .. L(signup.answer or "") .. "|r"
			elseif signup.answer == "late" then
				state = "  |cffffd100" .. L("late") .. "|r" .. state
			end
			table.insert(byColumn[key], Bis.ClassColor(signup.class) .. name .. "|r" .. state)
		end
	end
	local halves = { {}, {} }
	for _, c in ipairs({ { 1, "Tank", "Tanks" }, { 1, "Healer", "Healers" }, { 2, "Damage", "Damage" }, { 2, "other", "Not coming / maybe" } }) do
		local half, names = halves[c[1]], byColumn[c[2]]
		if #half > 0 then
			half[#half + 1] = ""
		end
		half[#half + 1] = string.format("|cffffd100%s (%d)|r", L(c[3]), #names)
		for _, name in ipairs(names) do
			half[#half + 1] = name
		end
	end
	local lines = {}
	for i = 1, raid and math.max(#halves[1], #halves[2]) or 0 do
		lines[i] = { left = halves[1][i], right = halves[2][i] }
	end
	return raid and string.format(L("Signed up: %s, %s"), raid.title or raid.instance or "Raid", when(raid.startsAt)) or L("Signups"), lines,
		L("Signups show here from a day before the raid.")
end

function Raids:OpenView(view)
	self.view = view
	self.scroll:SetVerticalScroll(0)
	Window:Refresh()
end

function Raids:RefreshView()
	-- Until one is picked: the signups when there is a raid, else the history.
	local raid = SoT.raid.Invite:Raid()
	local view = self.view or raid and "signups" or "history"
	local title, lines, empty = VIEWS[view]()
	self.viewTitle:SetText(title)
	self.viewText:SetText(#lines == 0 and empty or "")
	for i, line in ipairs(lines) do
		self:FillLine(self:Line(i), line)
	end
	for i = #lines + 1, #self.lines do
		self.lines[i].item = nil
		self.lines[i]:Hide()
	end
	self.content:SetHeight(math.max(#lines * ROW, 1))
	local leads = not IsInGroup() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
	self.invite:SetShown(view == "signups" and raid ~= nil and leads and true or false)
	for key, button in pairs(self.buttons) do
		button:SetAlpha(key == view and 1 or 0.7)
	end
end

function Raids:Refresh()
	self:RefreshStanding()
	self:RefreshLoot()
	self:RefreshComing()
	self:RefreshSaved()
	self:RefreshView()
end
