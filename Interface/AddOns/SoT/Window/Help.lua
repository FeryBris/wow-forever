-- The Help tab: sections on the left, the open one's text on the right. Every
-- explanation and command is here, not on the tabs; only a setting's is under
-- the setting (owner, 2026-12-19).
-- Each window's help is only about that window (owner, 2026-12-19): the council's
-- is SoT_EPGP\TabHelp.lua, on the same page. In Czech: HelpCs.lua, with the same
-- sections and lines.
--
-- A section: { title, lines }. A line: a text, { "/sot ...", "what it does" },
-- or { head = "a heading" }. A bar in a text would start the game's own
-- formatting codes: commands say "on / off".

local _, SoT = ...
local Window = SoT.window

local NAV, GAP = 150, 20 -- the sections' width; from there to the text
local BAR = 26 -- the scroll bar
local TOP = 6 -- above the first line: the scroll frame cuts off what is over its edge
local LEFT = 300 -- a command's width, its text after it

local Page = {}
Page.__index = Page

-- texts: a function a language, each returning the same sections.
function Window.HelpPage(parent, texts)
	local page = setmetatable({ texts = texts, parent = parent, buttons = {}, lines = {}, width = 0, current = 1 }, Page)
	local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
	scroll.scrollBarHideable = true
	scroll:SetPoint("TOPLEFT", NAV + GAP, 0)
	scroll:SetPoint("BOTTOMRIGHT", -BAR, 0)
	page.content = CreateFrame("Frame", nil, scroll)
	page.content:SetSize(1, 1)
	scroll:SetScrollChild(page.content)
	page.scroll = scroll
	scroll:HookScript("OnScrollRangeChanged", function()
		page:ShowBar()
	end)
	return page
end

-- The template leaves the bar's buttons there when everything fits.
function Page:ShowBar()
	local bar, height = self.scroll.ScrollBar, self.scroll:GetHeight()
	if bar and height and height > 0 then
		bar:SetShown(self.content:GetHeight() > height + 1)
	end
end

function Page:Button(i)
	local b = self.buttons[i]
	if not b then
		b = Window.Tab(self.parent, NAV, "", function()
			self:Select(i)
		end)
		b:SetPoint("TOPLEFT", 0, -(i - 1) * 28)
		-- Below each other: the open one's line is on the right, by its text.
		b.line:ClearAllPoints()
		b.line:SetPoint("TOPRIGHT")
		b.line:SetPoint("BOTTOMRIGHT")
		b.line:SetWidth(2)
		self.buttons[i] = b
	end
	return b
end

function Page:Load()
	self.sections = (self.texts[SoT.language] or self.texts.en)()
	for i, section in ipairs(self.sections) do
		self:Button(i).label:SetText(section.title)
	end
end

-- The whole page's width: the text wraps in what the sections leave.
function Page:Fit(width)
	width = math.max(math.floor(width) - NAV - GAP - BAR, 200)
	local resized = width ~= self.width
	self.width = width
	if not self.sections then
		self:Load()
	end
	if resized then
		self:Fill()
	end
end

function Page:Select(i)
	self.current = i
	self.scroll:SetVerticalScroll(0)
	self:Fill()
end

function Page:Line(i)
	local line = self.lines[i]
	if not line then
		line = { left = Window.Text(self.content), right = Window.Text(self.content) }
		line.left:SetWordWrap(true)
		line.right:SetWordWrap(true)
		line.left:SetSpacing(3)
		line.right:SetSpacing(3)
		self.lines[i] = line
	end
	return line
end

function Page:Fill()
	for i, b in ipairs(self.buttons) do
		b:SetActive(i == self.current)
	end
	local y = TOP
	local lines = self.sections[self.current].lines
	local left = math.min(LEFT, math.floor(self.width * 0.42))
	for i, data in ipairs(lines) do
		local line = self:Line(i)
		local command = type(data) == "table" and data[1]
		local head = type(data) == "table" and data.head
		if head and i > 1 then
			y = y + 8
		end
		SoT.SetFont(line.left, head and "GameFontNormalLarge" or "GameFontHighlight")
		line.left:SetWidth(command and left - 10 or self.width)
		line.left:SetText(command and "|cffffd100" .. command .. "|r" or head or data)
		line.left:ClearAllPoints()
		line.left:SetPoint("TOPLEFT", 0, -y)
		line.left:Show()
		local height = line.left:GetStringHeight() or 12
		line.right:SetShown(command and true or false)
		if command then
			SoT.SetFont(line.right, "GameFontHighlight")
			line.right:SetWidth(self.width - left)
			line.right:SetText(data[2])
			line.right:ClearAllPoints()
			line.right:SetPoint("TOPLEFT", left, -y)
			height = math.max(height, line.right:GetStringHeight() or 12)
		end
		y = y + height + 8
	end
	for i = #lines + 1, #self.lines do
		self.lines[i].left:Hide()
		self.lines[i].right:Hide()
	end
	self.content:SetSize(self.width, math.max(y, 1))
	self:ShowBar()
end

-- The members' ---------------------------------------------------------------

local HAVE = Window.HAVE

local function sections()
	local commands = {
		{ "/sot" .. (SoT.OpenWindow and " me" or ""), "This window." },
		{ "/sot guild", "The Guild tab." },
		{ "/sot bis, /bis", "The BiS lists." },
		{ "/sot bis war", "A class's list, by the start of its name." },
		{ "/sot settings", "The settings." },
		{ "/sot minimap", "The minimap icon on or off." },
		{ "/sot export", "Saves your character for the website now." },
		{ "/sot status", "What is saved, and when." },
		{ head = "If something is wrong" },
		{ "/sot quests", "How many quests SoT knows, and what it's still loading." },
		{ "/sot quest 1234", "What SoT knows about one quest, by its ID." },
	}
	if not SoT.OpenWindow then -- with SoT_EPGP it opens the council's
		table.insert(commands, 6, { "/sot help", "This help." })
	end
	return {
		{ title = "Start here", lines = {
			"SoT shows your character, the guild's BiS lists and your EPGP, and saves your characters for the Stalkers of Time website.",
			{ head = "How it reaches the website" },
			"SoT Companion, the program on your computer, carries everything: what SoT saves goes to the website, and the website's lists, EPGP and raids come back here.",
			"The game writes its files only at logout or with /reload. So for newer data: open SoT Companion, wait for it to sync, then type /reload.",
			"The bottom of this window says how old the website's data is.",
			"Get SoT Companion on the guild website: sot.sk/companion. Without it, SoT still saves your characters and your own BiS lists, but nothing comes from the website.",
			{ head = "What is sent" },
			"Only your own characters, and only those in the guild: gear, talents, quests and the like. Combat logs are a separate addon, SoT Logs, for those who want it.",
		} },
		{ title = "Guild", lines = {
			{ head = "EPGP" },
			"Everything on this tab comes from the website through SoT Companion.",
			"EP is what you earn by raiding, GP is what you pay for loot. PR is EP divided by GP: the higher it is, the sooner you get an item. An alt shares its main's.",
			"History shows every change and its reason. All loot shows everything you have won.",
			{ head = "Coming raids" },
			"The planned raids, how many are coming and your answer. You answer on the website or in Discord.",
			"Signups lists who comes to the raid that is on now or within a day. The raid's leader or an assistant can invite everyone with Invite signups.",
			{ head = "Your character on the website" },
			"SoT saves your character by itself. Save now does it at once; SoT Companion sends it after the next /reload or logout.",
		} },
		{ title = "My character", lines = {
			"Your BiS list slot by slot: the item, where it comes from, its enchant, and your other gear for that slot at the end of the row.",
			"The dropdown picks the list: the guild's for your class, or one you made. The guild's lists come from the website through SoT Companion.",
			"By raid shows only what you still miss, under the raid it drops in. By slot goes back.",
			{ head = "Icons" },
			Window.CHECK .. "  You wear it. A " .. HAVE.equipped.hex .. "green|r border means worn, a " .. HAVE.bags.hex .. "blue|r one in your bags or bank.",
			Window.CHECK .. "  In the enchant column: it's enchanted as the list says.",
			Window.OTHER .. "  It has another enchant than the list's. Hover it to see which.",
			Window.CROSS .. "  It isn't enchanted.",
			{ head = "Items" },
			"Hover an item for its tooltip, and hold Shift to compare it with what you wear.",
			"Click it to see how to get it. With the addon Questie you also see the quest, vendor or creature, and a click on a place shows it on the map.",
			"Right-click it to add it to one of your own lists. Shift-click puts its link in the chat.",
		} },
		{ title = "BiS lists", lines = {
			{ head = "Whose list" },
			"Guild is the guild's own. Wowhead and the other sites are there to look at. Mine are the ones you make.",
			"Guild, Wowhead and the other sites' lists come from the website through SoT Companion; the website fetches the sites' lists every week. Mine work without it.",
			"Pick a class and a spec, and the phase on the right. The small icons at the end of a row are the next best items for the slot.",
			{ head = "Your own lists" },
			"Copy to Mine starts a new list from the one that's open. You can have up to " .. SoT.own.MAX .. ".",
			"To add an item, type its name or ID in the box, shift-click it, or drag it there. Names find items that are on the other lists. Click a slot first to choose which one it goes to.",
			"Rename: type the name, Enter saves it, Esc leaves it as it was. Delete asks for a second click.",
			"SoT Companion takes your lists to the website too, where the council sees them.",
		} },
		{ title = "Commands", lines = commands },
	}
end

local Help = { title = "Help" }
Window.tabs.help = Help

function Help:Create(panel)
	self.page = Window.HelpPage(panel, { en = sections, cs = Window.HelpCs })
end

function Help:Refresh()
	self.page:Fit(Window.WIDTH - 2 * Window.PAD)
end
