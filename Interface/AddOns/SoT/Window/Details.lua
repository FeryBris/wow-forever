-- How to get an item: a small panel at the mouse, opened by a click on an
-- item in the lists. The list's own "Boss - Raid", and from QuestieDB (Questie's
-- database, when installed) the quest, vendor or creature with its place.
-- Hover a quest: its tooltip. Click a line with a place: the map with a pin.
--
-- GetLibQuestieDB(contract, addon): .Item / .Quest / .Npc / .Object, each
-- .Get(id, field). Places: spawns = { [areaID] = { { x, y } } }, -1: inside an
-- instance. Area to map: Questie's ZoneDB.

local _, SoT = ...
local L = SoT.L
local Window = SoT.window

local Details = {}
SoT.details = Details

local WIDTH, LINE, MAX_LINES = 330, 18, 14
local MAX_PLACES = 4 -- vendors or creatures shown
local GOLD, GREY = "|cffffd100", "|cff888888"

local db, asked
local function get(kind, id, field)
	if not asked then
		asked = true
		db = GetLibQuestieDB and GetLibQuestieDB(6, "SoT") or nil
	end
	if not db or not id then
		return nil
	end
	local ok, value = pcall(db[kind].Get, id, field)
	return ok and value or nil
end

-- Race and class masks: bit n - 1 for ID n (over 32 bits, so no bit library).
local function allows(mask, id)
	return not mask or mask == 0 or math.floor(mask / 2 ^ (id - 1)) % 2 == 1
end

local function forPlayer(questID)
	local _, _, race = UnitRace("player")
	local _, _, class = UnitClass("player")
	return allows(get("Quest", questID, "requiredRaces"), race) and allows(get("Quest", questID, "requiredClasses"), class)
end

-- { text, map, x, y }: a creature's or object's name and its place.
local function place(kind, id)
	local name = get(kind, id, "name")
	if not name then
		return nil
	end
	local out = { name = name }
	local area, spots = next(get(kind, id, "spawns") or {})
	local spot = spots and spots[1]
	local zone = get(kind, id, "zoneID")
	local zoneName = area and C_Map.GetAreaInfo(area) or zone and zone > 0 and C_Map.GetAreaInfo(zone)
	out.text = name .. (zoneName and GREY .. " - " .. zoneName .. "|r" or "")
	if spot and spot[1] > 0 then
		out.x, out.y = spot[1], spot[2]
		out.text = out.text .. GREY .. string.format(" %d, %d|r", out.x, out.y)
		local zones = QuestieLoader and QuestieLoader:ImportModule("ZoneDB")
		local ok, map = pcall(function()
			return zones:GetUiMapIdByAreaId(area)
		end)
		out.map = ok and map or nil
	end
	return out
end

local function showMap(at)
	if InCombatLockdown() then
		SoT.Print(L("the map opens after combat."))
		return
	end
	if C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(at.map) then
		C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(at.map, at.x / 100, at.y / 100))
		if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
			C_SuperTrack.SetSuperTrackedUserWaypoint(true)
		end
	end
	OpenWorldMap(at.map)
end

local function questState(questID)
	if C_QuestLog.IsQuestFlaggedCompleted(questID) then
		return "|cff1eff1e" .. L("Done") .. "|r"
	elseif C_QuestLog.IsOnQuest(questID) then
		return "|cff1accff" .. L("In your quest log") .. "|r"
	end
	return GOLD .. L("Not done") .. "|r"
end

local function questTooltip(questID)
	GameTooltip:AddLine(get("Quest", questID, "name"), 1, 0.82, 0)
	GameTooltip:AddLine(questState(questID))
	local level, from = get("Quest", questID, "questLevel"), get("Quest", questID, "requiredLevel")
	if level and level > 0 then
		GameTooltip:AddLine(L("Level ") .. level .. (from and L(" (from ") .. from .. ")" or ""), 1, 1, 1)
	end
	for _, text in ipairs(get("Quest", questID, "objectivesText") or {}) do
		GameTooltip:AddLine(text, 0.9, 0.9, 0.9, true)
	end
	-- preQuestSingle: any one of them opens it; preQuestGroup: all.
	for _, field in ipairs({ "preQuestSingle", "preQuestGroup" }) do
		for _, before in pairs(get("Quest", questID, field) or {}) do
			if before > 0 and get("Quest", before, "name") and forPlayer(before) then
				GameTooltip:AddLine(L("First: ") .. get("Quest", before, "name") .. " - " .. questState(before), 0.41, 0.8, 0.94, true)
			end
		end
	end
end

-- The lines ------------------------------------------------------------------

-- label, and one of: text, at (place), quest (ID), item (ID)
local function add(lines, label, line)
	if line and #lines < MAX_LINES then
		line.label = label
		lines[#lines + 1] = line
	end
end

local function addPlace(lines, label, kind, id)
	local at = place(kind, id)
	add(lines, label, at and { text = at.text, at = at.map and at })
end

-- startedBy / finishedBy: { creatures, objects, items }
local function addGivers(lines, label, givers)
	givers = givers or {}
	for _, id in pairs(givers[1] or {}) do
		addPlace(lines, label, "Npc", id)
		return
	end
	for _, id in pairs(givers[2] or {}) do
		addPlace(lines, label, "Object", id)
		return
	end
	for _, id in pairs(givers[3] or {}) do
		add(lines, label, { item = id, text = Window.ItemName({ id = id, name = get("Item", id, "name") }) })
		return
	end
end

-- The lists only name an item's token; its ID is in SoT_WebData.bis, with the
-- piece it buys.
local function tokenOf(item)
	local bis = type(SoT_WebData) == "table" and SoT_WebData.bis
	for id, uses in pairs(item.name and type(bis) == "table" and bis or {}) do
		for _, use in ipairs(uses) do
			if use.piece == item.name then
				return id
			end
		end
	end
end

local function linesOf(item)
	local lines = {}
	local from = Window.From(item)
	add(lines, L("From"), from ~= "" and { text = from })
	if item.token and item.token ~= "" then
		local id = tokenOf(item)
		add(lines, L("Token"), { item = id, text = id and Window.ItemName({ id = id, name = item.token }) or item.token })
	end

	for _, questID in pairs(get("Item", item.id, "questRewards") or {}) do
		if forPlayer(questID) and get("Quest", questID, "name") then
			add(lines, "Quest", { quest = questID, text = GOLD .. get("Quest", questID, "name") .. "|r  " .. questState(questID) })
			addGivers(lines, L("Starts"), get("Quest", questID, "startedBy"))
			addGivers(lines, L("Ends"), get("Quest", questID, "finishedBy"))
		end
	end

	local faction = UnitFactionGroup("player") == "Alliance" and "A" or "H"
	local count = 0
	for _, id in pairs(get("Item", item.id, "vendors") or {}) do
		local friendly = get("Npc", id, "friendlyToFaction")
		if count < MAX_PLACES and (not friendly or friendly:find(faction)) then
			count = count + 1
			addPlace(lines, L("Vendor"), "Npc", id)
		end
	end

	local drops = get("Item", item.id, "npcDrops") or {}
	-- Dozens of creatures is a world drop: their names say nothing.
	if #drops <= MAX_PLACES then
		for _, id in pairs(drops) do
			local known = get("Npc", id, "friendlyToFaction")
			if not (known and known:find(faction)) then -- pickpocket and vendor leftovers
				addPlace(lines, L("Drops"), "Npc", id)
			end
		end
	end
	return lines
end

-- The panel ------------------------------------------------------------------

function Details:Line(i)
	local line = self.lines[i]
	if line then
		return line
	end
	line = CreateFrame("Button", nil, self.frame)
	line:SetSize(WIDTH - 20, LINE)
	line:SetPoint("TOPLEFT", 10, -62 - (i - 1) * LINE)
	line:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	line.label = Window.Text(line, "GameFontDisableSmall", 46)
	line.label:SetPoint("LEFT", 2, 0)
	line.text = Window.Text(line, "GameFontHighlightSmall", WIDTH - 72)
	line.text:SetPoint("LEFT", 50, 0)
	line:SetScript("OnEnter", function(self)
		local data = self.data
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if data.item then
			GameTooltip:SetItemByID(data.item)
		elseif data.quest then
			questTooltip(data.quest)
		else
			GameTooltip:AddLine(data.text, 1, 1, 1, true) -- whole, when the line cuts it off
			if data.at then
				GameTooltip:AddLine(L("Click: show on the map"), 0.53, 0.53, 0.53)
			end
		end
		if not data.item then
			SoT.TipFonts(GameTooltip)
		end
		GameTooltip:Show()
		if data.item then
			Window.CompareOnShift(self)
		end
	end)
	line:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	line:SetScript("OnClick", function(self)
		if self.data.at then
			showMap(self.data.at)
		end
	end)
	self.lines[i] = line
	return line
end

function Details:Create()
	local frame = CreateFrame("Frame", nil, Window.frame, "BackdropTemplate")
	frame:SetWidth(WIDTH)
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	frame:SetBackdropColor(0.05, 0.05, 0.05, 0.97)
	frame:SetBackdropBorderColor(0.6, 0.5, 0.2)
	frame:SetScript("OnHide", function(self)
		self:Hide() -- also with the window, so it doesn't come back with it
	end)
	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 0, 0)
	close:SetScript("OnClick", function()
		frame:Hide()
	end)
	self.frame, self.lines = frame, {}
	local head = Window.ItemRow(frame, WIDTH - 50, 26, 2)
	head:SetPoint("TOPLEFT", 10, -10)
	head.name = Window.Text(head, "GameFontNormal", WIDTH - 90)
	head.name:SetPoint("LEFT", 34, 0)
	head.onPick, head.noDetails = function() end, true -- it is open already
	self.head = head
	local title = Window.Text(frame, "GameFontNormalSmall")
	title:SetPoint("TOPLEFT", 12, -43)
	title:SetText(L("How to get it"))
	self.hint = Window.Text(frame, "GameFontDisableSmall", WIDTH - 24)
	self.hint:SetPoint("BOTTOMLEFT", 12, 10)
	frame:Hide()
end

function Details:Refresh()
	if not self.frame or not self.frame:IsShown() then
		return
	end
	Window.FillItem(self.head, self.item)
	local lines = linesOf(self.item)
	local places = false
	for i, data in ipairs(lines) do
		local line = self:Line(i)
		line.data = data
		line.label:SetText(data.label)
		line.text:SetText(data.text)
		line:Show()
		places = places or data.at ~= nil and data.at ~= false
	end
	for i = #lines + 1, #self.lines do
		self.lines[i]:Hide()
	end
	self.hint:SetText(not db and L("With Questie installed: quests, vendors and places.") or "")
	self.frame:SetHeight(62 + #lines * LINE + 28)
	SoT.Fonts(self.frame)
end

-- Beside the mouse, not under it: a second click still reaches the item.
local function toCursor(frame)
	local x, y = GetCursorPosition()
	local scale = frame:GetEffectiveScale()
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 16, y / scale - 8)
end

-- The same item again closes it.
function Details:Toggle(item)
	if not self.frame then
		self:Create()
	end
	if self.frame:IsShown() and self.item.id == item.id then
		self.frame:Hide()
		return
	end
	self.item = item
	GameTooltip:Hide() -- it would lie over the panel
	toCursor(self.frame)
	self.frame:Show()
	self:Refresh()
end
