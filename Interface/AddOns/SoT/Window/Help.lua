-- The Help tab: sections on the left, the open one's text on the right. Every
-- explanation and command is here, not on the tabs (owner, 2026-12-19).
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
local LEFT = 300 -- a command's width, its text after it

local TOP = 34 -- the open section's title and the language above the text

-- The language of both windows' help is SoTDB.helpLanguage. Czech: the game's
-- font lacks some of its letters, so it comes with its own (the website's).
-- These names are in the game's, hence not "Cestina" with its accents.
local LANGUAGES = { { key = "en", label = "English" }, { key = "cs", label = "Czech" } }
local FONT = { cs = "Interface\\AddOns\\SoT\\Media\\Nunito.ttf" }

local function language()
	return SoTDB.helpLanguage or "en"
end

-- The game's font object, then the language's own font in that size.
local function setFont(fs, object, size)
	fs:SetFontObject(object)
	if FONT[language()] then
		fs:SetFont(FONT[language()], size, "")
	end
end

local Page = {}
Page.__index = Page

-- texts: a function a language, each returning the sections.
function Window.HelpPage(parent, texts)
	local page = setmetatable({ texts = texts, parent = parent, buttons = {}, lines = {}, width = 0, current = 1 }, Page)
	page.title = Window.Text(parent, "GameFontNormalLarge")
	page.title:SetPoint("TOPLEFT", NAV + GAP, -6)
	page.language = Window.Dropdown(parent, 110, function(root)
		for _, l in ipairs(LANGUAGES) do
			root:CreateRadio(l.label, function()
				return language() == l.key
			end, function()
				SoTDB.helpLanguage = l.key
				page:Load()
			end)
		end
	end)
	page.language:SetPoint("TOPRIGHT", 0, 0)
	local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
	scroll.scrollBarHideable = true
	scroll:SetPoint("TOPLEFT", NAV + GAP, -TOP)
	scroll:SetPoint("BOTTOMRIGHT", -BAR, 0)
	page.content = CreateFrame("Frame", nil, scroll)
	page.content:SetSize(1, 1)
	scroll:SetScrollChild(page.content)
	page.scroll = scroll
	return page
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

-- The sections in the chosen language; every language has the same ones.
function Page:Load()
	self.loaded = language()
	self.sections = (self.texts[self.loaded] or self.texts.en)()
	for i, section in ipairs(self.sections) do
		local b = self:Button(i)
		setFont(b.label, "GameFontNormal", 13)
		b.label:SetText(section.title)
	end
	for _, l in ipairs(LANGUAGES) do
		if l.key == self.loaded then
			self.language:OverrideText(l.label)
		end
	end
	self:Select(self.current)
end

-- The whole page's width: the text wraps in what the sections leave.
function Page:Fit(width)
	width = math.max(math.floor(width) - NAV - GAP - BAR, 200)
	local resized = width ~= self.width
	self.width = width
	if self.loaded ~= language() then -- also when the other window changed it
		self:Load()
	elseif resized then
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
		self.lines[i] = line
	end
	return line
end

function Page:Fill()
	setFont(self.title, "GameFontNormalLarge", 18)
	self.title:SetText(self.sections[self.current].title)
	for i, b in ipairs(self.buttons) do
		b:SetActive(i == self.current)
	end
	local y = 0
	local lines = self.sections[self.current].lines
	local left = math.min(LEFT, math.floor(self.width * 0.42))
	for i, data in ipairs(lines) do
		local line = self:Line(i)
		local command = type(data) == "table" and data[1]
		local head = type(data) == "table" and data.head
		if head and i > 1 then
			y = y + 8
		end
		setFont(line.left, head and "GameFontNormal" or "GameFontHighlight", head and 15 or 13)
		line.left:SetWidth(command and left - 10 or self.width)
		line.left:SetText(command and "|cffffd100" .. command .. "|r" or head or data)
		line.left:ClearAllPoints()
		line.left:SetPoint("TOPLEFT", 0, -y)
		line.left:Show()
		local height = line.left:GetStringHeight() or 12
		line.right:SetShown(command and true or false)
		if command then
			setFont(line.right, "GameFontHighlight", 13)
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
end

-- The members' ---------------------------------------------------------------

local HAVE = Window.HAVE

local function sections()
	local commands = {
		{ "/sot" .. (SoT.OpenWindow and " me" or ""), "This window." },
		{ "/sot guild", "The Guild tab." },
		{ "/sot bis, or /bis", "The BiS lists." },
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
			{ head = "What is sent" },
			"Only your own characters, and only those in the guild: gear, talents, quests and the like. Combat logs are a separate addon, SoT Logs, for those who want it.",
		} },
		{ title = "Guild", lines = {
			{ head = "EPGP" },
			"EP is what you earn by raiding, GP is what you pay for loot. PR is EP divided by GP: the higher it is, the sooner you get an item. An alt shares its main's.",
			"History shows every change and its reason. All loot shows everything you have won.",
			{ head = "Coming raids" },
			"The planned raids, how many are coming and your answer. You answer on the website or in Discord.",
			"Signups lists who comes to the raid that is on now or within a day. The raid's leader or an assistant can invite everyone with Invite signups.",
			{ head = "Your character on the website" },
			"SoT saves your character by itself. Save now does it at once; it's sent after the next /reload or logout.",
		} },
		{ title = "My character", lines = {
			"Your BiS list slot by slot: the item, where it comes from, its enchant, and your other gear for that slot at the end of the row.",
			"The dropdown picks the list: the guild's for your class, or one you made.",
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
			"Pick a class and a spec, and the phase on the right. The small icons at the end of a row are the next best items for the slot.",
			{ head = "Your own lists" },
			"Copy to Mine starts a new list from the one that's open. You can have up to " .. SoT.own.MAX .. ".",
			"To add an item, type its name or ID in the box, shift-click it, or drag it there. Names find items that are on the other lists. Click a slot first to choose which one it goes to.",
			"Rename: type the name, Enter saves it, Esc leaves it as it was. Delete asks for a second click.",
			"Your lists are saved for the website too, where the council sees them.",
		} },
		{ title = "Settings", lines = {
			{ head = "Minimap icon" },
			"A click opens this window" .. (SoT.OpenWindow and "" or ", a right-click the settings") .. ". Drag it around the minimap. If you hid it, /sot minimap brings it back.",
			{ head = "BiS lists on item tooltips" },
			"Every item's tooltip says whether it's on your BiS list, and for which specs it's BiS.",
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
