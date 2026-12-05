-- Raids tab, laid out like HeadCount's window: the raids SoTRaid recorded
-- (SoTRaidDB.current and .records) on the left; the selected raid on the
-- right with its own tabs Players | Bench | Bosses | Loot.
--
--   Players: raid list / bench / offline time (HeadCount's Raid list, Wait
--            list and Offline segments), when they came and went, how many
--            kills they were in. Hover: their loot.
--   Bench:   SoTRaid's bench list. Raid groups 7 and 8 (/sotraid
--            benchgroups) put people on it by themselves and they stay on
--            it after leaving; SoTEPGP gives the bench its bench % of boss
--            EP. While recording, Add / Remove for people outside the group.
--   Bosses:  kills and who was there (hover).
--   Loot:    what dropped (and awards by hand), hover for the item.
--
-- At the top: Start raid (by hand) or, while recording, Add boss kill and
-- End raid.

local _, ns = ...

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.raids = Tab

local LEFT_WIDTH = 380
local RIGHT_TOP = 44 -- the right side's top, from the tab's top (under End raid)
local SUB_TOP = 80 -- the right tables' frame top, from the right side's top
local BENCH_BOTTOM = 54 -- the bench row under the Bench table
local SUBTABS = { "players", "bench", "bosses", "loot" }
local SUBTAB_TITLES = { players = "Players", bench = "Bench", bosses = "Bosses", loot = "Loot" }

local RECORDING = { r = 0.3, g = 0.9, b = 0.3, a = 1 }
local BENCH = { r = 0.6, g = 0.75, b = 1, a = 1 }
local OFFLINE = { r = 1, g = 0.5, b = 0.4, a = 1 }
local WHITE = { r = 0.9, g = 0.9, b = 0.9, a = 1 }
local GOLD = { r = 1, g = 0.82, b = 0, a = 1 }

-- Cells that sort by a number and show it formatted ---------------------

local function hm(seconds)
	return string.format("%d:%02d", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
end

local function formatted(format)
	return function(_, cellFrame, data, _, _, realrow, column, fShow)
		local row = fShow and realrow and data[realrow]
		local cell = row and row.cols[column]
		local text = ""
		if cell and cell.value and cell.value ~= 0 then
			text = format(cell.value)
		elseif cell then
			text = "-"
		end
		cellFrame.text:SetText(text)
		local c = (cell and cell.value ~= 0 and cell.color) or (cell and ns.GREY) or WHITE
		cellFrame.text:SetTextColor(c.r, c.g, c.b, c.a)
	end
end

local durationCell = formatted(hm)
local clockCell = formatted(function(t)
	return date("%H:%M", t)
end)

local function linkCell(_, cellFrame, data, _, _, realrow, _, fShow)
	local row = fShow and realrow and data[realrow]
	cellFrame.text:SetText(row and row.link or "")
end

local LEFT_COLS = {
	{ name = "Date", width = 110, sort = ST.SORT_DSC, defaultsort = ST.SORT_DSC },
	{ name = "Raid", width = 160 },
	{ name = "Players", width = 50, align = "RIGHT" },
	{ name = "", width = 60, align = "CENTER" },
}

local SUB_COLS = {
	players = {
		{ name = "Name", width = 140, defaultsort = ST.SORT_ASC },
		{ name = "Raid", width = 60, align = "RIGHT", DoCellUpdate = durationCell, sort = ST.SORT_DSC,
			defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = "Bench", width = 60, align = "RIGHT", DoCellUpdate = durationCell, defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = "Offline", width = 60, align = "RIGHT", DoCellUpdate = durationCell, defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = "Came", width = 55, align = "CENTER", DoCellUpdate = clockCell, defaultsort = ST.SORT_ASC, sortnext = 1 },
		{ name = "Left", width = 55, align = "CENTER", DoCellUpdate = clockCell, defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = "Bosses", width = 50, align = "RIGHT", defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = "Items", width = 45, align = "RIGHT", defaultsort = ST.SORT_DSC, sortnext = 1 },
	},
	bench = {
		{ name = "Name", width = 160, defaultsort = ST.SORT_ASC },
		{ name = "Bench time", width = 80, align = "RIGHT", DoCellUpdate = durationCell, sort = ST.SORT_DSC,
			defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = "Raid time", width = 80, align = "RIGHT", DoCellUpdate = durationCell, defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = "Now", width = 140 },
	},
	bosses = {
		{ name = "Time", width = 60, DoCellUpdate = clockCell, sort = ST.SORT_ASC, defaultsort = ST.SORT_ASC },
		{ name = "Boss", width = 260 },
		{ name = "Players", width = 70, align = "RIGHT" },
	},
	loot = {
		{ name = "Time", width = 55, DoCellUpdate = clockCell, sort = ST.SORT_ASC, defaultsort = ST.SORT_ASC },
		{ name = "Item", width = 200, DoCellUpdate = linkCell },
		{ name = "Looter", width = 130 },
		{ name = "From", width = 130 },
	},
}

-- Data ---------------------------------------------------------------------

local function raids()
	local db = SoTRaidDB
	if type(db) ~= "table" then
		return nil
	end
	local list = {}
	if db.current then
		list[#list + 1] = db.current
	end
	for _, raid in pairs(db.records or {}) do
		list[#list + 1] = raid
	end
	return list
end

local function classColor(raid, name)
	local player = raid.players and raid.players[name]
	return ns.ClassColor(player and player.class) or WHITE
end

function Tab:LeftData()
	local rows = {}
	for _, raid in ipairs(raids() or {}) do
		local recording = SoTRaidDB.current == raid
		rows[#rows + 1] = {
			raid = raid,
			cols = {
				{ value = date("%Y-%m-%d %H:%M", raid.start) },
				{ value = raid.zone or "?" },
				{ value = ns.Count(raid.players) },
				{ value = recording and "recording" or (raid.manual and "by hand" or ""),
					color = recording and RECORDING or ns.GREY },
			},
		}
	end
	return rows
end

-- Per player: seconds per segment kind, first and last seen.
local function times(player)
	local out = { raid = 0, bench = 0, offline = 0 }
	for _, segment in ipairs(player.segments or {}) do
		out[segment.kind] = (out[segment.kind] or 0) + (segment.e - segment.s)
		out.came = math.min(out.came or segment.s, segment.s)
		out.left = math.max(out.left or segment.e, segment.e)
	end
	return out
end

function Tab:PlayersData(raid)
	local kills, items = {}, {}
	for _, boss in ipairs(raid.bosses or {}) do
		for _, name in ipairs(boss.players or {}) do
			kills[name] = (kills[name] or 0) + 1
		end
	end
	for _, item in ipairs(raid.loot or {}) do
		if item.looter then
			items[item.looter] = (items[item.looter] or 0) + 1
		end
	end
	local rows = {}
	for name, player in pairs(raid.players or {}) do
		local t = times(player)
		rows[#rows + 1] = {
			name = name,
			cols = {
				{ value = name, color = classColor(raid, name) },
				{ value = t.raid, color = WHITE },
				{ value = t.bench, color = BENCH },
				{ value = t.offline, color = OFFLINE },
				{ value = t.came or 0, color = WHITE },
				{ value = t.left or 0, color = WHITE },
				{ value = kills[name] or 0 },
				{ value = items[name] or 0 },
			},
		}
	end
	return rows
end

function Tab:BenchData(raid)
	local recording = SoTRaidDB.current == raid
	local inGroup = {}
	if recording then
		local _, seen = ns.LootCouncil:RaidMembers()
		inGroup = seen
	end
	local names = {}
	for name in pairs(raid.bench or {}) do
		names[name] = true
	end
	for name, player in pairs(raid.players or {}) do
		if times(player).bench > 0 then
			names[name] = true
		end
	end
	local rows = {}
	for name in pairs(names) do
		local player = raid.players and raid.players[name]
		local t = player and times(player) or { raid = 0, bench = 0 }
		local now = ""
		if recording then
			local group = inGroup[name]
			if not raid.bench[name] then
				now = "off the bench"
			elseif type(group) == "number" then
				now = "in group " .. group
			else
				now = "not in the group"
			end
		end
		rows[#rows + 1] = {
			name = name,
			cols = {
				{ value = name, color = classColor(raid, name) },
				{ value = t.bench, color = BENCH },
				{ value = t.raid, color = WHITE },
				{ value = now, color = ns.GREY },
			},
		}
	end
	return rows
end

function Tab:BossesData(raid)
	local rows = {}
	for _, boss in ipairs(raid.bosses or {}) do
		rows[#rows + 1] = {
			boss = boss,
			cols = {
				{ value = boss.t or 0, color = WHITE },
				{ value = tostring(boss.name), color = GOLD },
				{ value = #(boss.players or {}) },
			},
		}
	end
	return rows
end

function Tab:LootData(raid)
	local rows = {}
	for _, item in ipairs(raid.loot or {}) do
		rows[#rows + 1] = {
			link = item.link or item.name or tostring(item.id),
			cols = {
				{ value = item.t or 0, color = WHITE },
				{ value = item.name or "" },
				{ value = tostring(item.looter), color = classColor(raid, item.looter) },
				{ value = item.awardId and (tostring(item.source) .. " (by hand)") or tostring(item.source),
					color = ns.GREY },
			},
		}
	end
	return rows
end

-- The right side -------------------------------------------------------------

function Tab:Sub()
	ns.db.window = ns.db.window or {}
	return ns.db.window.raidsSub or "players"
end

function Tab:Summary(raid)
	if not raid then
		return "Click a raid on the left."
	end
	local finish = raid.finish or raid.lastSeen or raid.start
	return string.format("|cffffd100%s|r  %s  %s - %s (%s)\n%d players, %d on the bench, %d bosses, %d items%s",
		tostring(raid.zone), tostring(raid.difficulty or ""), date("%Y-%m-%d %H:%M", raid.start),
		date("%H:%M", finish), hm(finish - raid.start), ns.Count(raid.players), ns.Count(raid.bench),
		#(raid.bosses or {}), #(raid.loot or {}),
		raid == SoTRaidDB.current and "  |cff4ce64crecording|r" or "")
end

function Tab:RefreshRight()
	local raid = self.selected
	local sub = self:Sub()
	self.summary:SetText(self:Summary(raid))
	for _, key in ipairs(SUBTABS) do
		local shown = key == sub
		self.subs[key]:SetShown(shown)
		if shown then
			self.subButtons[key]:LockHighlight()
		else
			self.subButtons[key]:UnlockHighlight()
		end
	end
	local data = {}
	if raid then
		if sub == "players" then
			data = self:PlayersData(raid)
		elseif sub == "bench" then
			data = self:BenchData(raid)
		elseif sub == "bosses" then
			data = self:BossesData(raid)
		else
			data = self:LootData(raid)
		end
	end
	self.subs[sub].st:SetData(data)
	self.benchControls:SetShown(sub == "bench" and raid ~= nil and raid == SoTRaidDB.current)
end

function Tab:Refresh()
	if not self.left then
		return
	end
	local list = raids()
	local current = list and SoTRaidDB.current
	self.missing:SetShown(list == nil)
	self.startControls:SetShown(list ~= nil and current == nil)
	self.raidControls:SetShown(current ~= nil)
	-- The raid being recorded until another is clicked; a finished raid
	-- stays selected (it moves to the records).
	if not self.selected and current then
		self.selected = current
	end
	self.left:SetData(self:LeftData())
	self.left:ClearSelection()
	for i, row in ipairs(self.left.data) do
		if row.raid == self.selected then
			self.left:SetSelection(i)
		end
	end
	self:RefreshRight()
end

function Tab:Status()
	local list = raids()
	if not list then
		return "SoTRaid isn't installed."
	end
	if self:Sub() == "bench" then
		local groups = SoTRaidDB.settings and SoTRaidDB.settings.benchGroups or {}
		return #groups > 0 and ("Raid groups " .. table.concat(groups, " and ")
			.. " are the bench by themselves; they stay on it after leaving (/sotraid benchgroups).")
			or "No bench groups (/sotraid benchgroups 7 8)."
	end
	local current = SoTRaidDB.current
	return current and ("Recording " .. tostring(current.zone)
		.. (current.manual and " (started by hand: ends with End raid)." or ". Ends by itself after 30 min outside."))
		or "Not recording. A raid starts by itself in a raid group inside a raid instance, or with Start raid."
end

-- Controls -------------------------------------------------------------------

StaticPopupDialogs.SOTEPGP_END_RAID = {
	text = "End the raid %s?\nIt is saved for SoT Companion; a new one starts by itself in a raid instance.",
	button1 = YES,
	button2 = NO,
	OnAccept = function()
		SoTRaid_End()
		ns.Window:Refresh()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

-- Top row. Not recording: Start raid (by hand: when it didn't start by
-- itself, or outside a raid instance; it then ends only by hand).
-- Recording: End raid, and a boss kill that wasn't caught (boss EP too,
-- for an officer).
function Tab:CreateRaidControls(holder)
	local start = CreateFrame("Frame", nil, holder)
	start:SetPoint("TOPLEFT", 0, 0)
	start:SetSize(600, 30)
	local raidName = ns.EditBox(start, 200, "Raid name (empty: the zone you're in)")
	raidName:SetPoint("TOPLEFT", 8, -18)
	local startButton = ns.Button(start, "Start raid", 110)
	startButton:SetPoint("LEFT", raidName, "RIGHT", 10, 0)
	startButton:SetScript("OnClick", function()
		if SoTRaid_Start(raidName:GetText()) then
			raidName:SetText("")
			Tab.selected = nil
			ns.Window:Refresh()
		end
	end)

	local running = CreateFrame("Frame", nil, holder)
	running:SetPoint("TOPLEFT", 0, 0)
	running:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
	running:SetHeight(30)
	local boss = ns.EditBox(running, 200, "Boss kill that wasn't caught")
	boss:SetPoint("TOPLEFT", 8, -18)
	local bossButton = ns.Button(running, "Add boss kill", 110)
	bossButton:SetPoint("LEFT", boss, "RIGHT", 10, 0)
	bossButton:SetScript("OnClick", function()
		-- ":" would break the ledger's boss ids (boss:<boss>:<date>)
		local name = boss:GetText():gsub(":", ""):match("^%s*(.-)%s*$")
		local difficulty = name ~= "" and SoTRaid_AddBoss(name)
		if not difficulty then
			ns.Print("type the boss's name first.")
			return
		end
		boss:SetText("")
		if ns.IsOfficer() then
			ns.LootCouncil:AwardBoss(nil, name, difficulty)
		else
			ns.Print("%s recorded; boss EP comes from an officer.", name)
		end
		ns.Window:Refresh()
	end)
	local endButton = ns.Button(running, "End raid", 100)
	endButton:SetPoint("TOPRIGHT", running, "TOPRIGHT", -8, -16)
	endButton:SetScript("OnClick", function()
		local raid = SoTRaidDB.current
		StaticPopup_Show("SOTEPGP_END_RAID", raid and tostring(raid.zone) or "")
	end)
	self.startControls, self.raidControls = start, running
end

-- Bench by hand, for the raid being recorded: someone outside the group.
-- (The bench groups need nothing; moving a player out of them takes them off.)
function Tab:CreateBenchControls(parent)
	local c = CreateFrame("Frame", nil, parent)
	c:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 4)
	c:SetSize(500, 46)
	local name = ns.EditBox(c, 160, "Bench by hand: First Last")
	name:SetPoint("BOTTOMLEFT", 8, 4)

	local function change(add)
		local raid = SoTRaidDB and SoTRaidDB.current
		local who = ns.CanonicalName(name:GetText())
		if not raid or who == "" then
			ns.Print("type the player's name first (or click them in the list).")
			return
		end
		raid.bench[who] = add or nil
		ns.Print("%s is %s the bench.", who, add and "on" or "off")
		name:SetText("")
		ns.Window:Refresh()
	end
	local add = ns.Button(c, "Add to bench", 120)
	add:SetPoint("LEFT", name, "RIGHT", 10, 0)
	add:SetScript("OnClick", function()
		change(true)
	end)
	local remove = ns.Button(c, "Remove from bench", 140)
	remove:SetPoint("LEFT", add, "RIGHT", 6, 0)
	remove:SetScript("OnClick", function()
		change(false)
	end)
	self.benchName = name
	return c
end

local function showPlayers(owner, title, names)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddLine(title)
	local sorted = {}
	for _, name in ipairs(names) do
		sorted[#sorted + 1] = name
	end
	table.sort(sorted)
	-- a few per line, so 40 names stay readable
	for i = 1, #sorted, 4 do
		GameTooltip:AddLine(table.concat(sorted, ", ", i, math.min(i + 3, #sorted)), 1, 1, 1)
	end
	GameTooltip:Show()
end

function Tab:CreateSub(parent, key)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetAllPoints(parent)
	local st = ST:CreateST(SUB_COLS[key], 10, 16, nil, frame)
	st.frame:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -SUB_TOP)
	local events = {
		OnLeave = function()
			GameTooltip:Hide()
			return false
		end,
	}
	if key == "players" then
		-- Hover: the player's loot in this raid (HeadCount's player info).
		events.OnEnter = function(rowFrame, _, data, _, _, realrow)
			local row = realrow and data[realrow]
			local raid = Tab.selected
			if row and raid then
				GameTooltip:SetOwner(rowFrame, "ANCHOR_RIGHT")
				GameTooltip:AddLine(row.name)
				local any = false
				for _, item in ipairs(raid.loot or {}) do
					if item.looter == row.name then
						GameTooltip:AddLine((item.link or item.name or "?") .. "  |cff8c8c8c" .. tostring(item.source) .. "|r")
						any = true
					end
				end
				if not any then
					GameTooltip:AddLine("No loot", 0.55, 0.55, 0.55)
				end
				GameTooltip:Show()
			end
			return false
		end
	elseif key == "bench" then
		events.OnClick = function(_, _, data, _, _, realrow)
			if realrow and data[realrow] then
				Tab.benchName:SetText(data[realrow].name)
			end
			return false
		end
	elseif key == "bosses" then
		events.OnEnter = function(rowFrame, _, data, _, _, realrow)
			local row = realrow and data[realrow]
			if row then
				showPlayers(rowFrame, tostring(row.boss.name), row.boss.players or {})
			end
			return false
		end
	else
		events.OnEnter = function(_, cellFrame, data, _, _, realrow, column)
			if realrow and column == 2 and data[realrow] then
				ns.LinkTooltip(cellFrame, data[realrow].link)
			end
			return false
		end
	end
	st:RegisterEvents(events)
	frame.st = st
	return frame
end

function Tab:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")

	-- Left: the raids.
	local left = ST:CreateST(LEFT_COLS, 20, 16, nil, holder)
	left.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -50)
	left:EnableSelection(true)
	left:RegisterEvents({
		OnClick = function(_, _, data, _, _, realrow)
			if realrow and data[realrow] then
				Tab.selected = data[realrow].raid
				Tab:Refresh()
				return true
			end
			return false
		end,
	})
	self.left = left

	-- Right: the selected raid.
	local right = CreateFrame("Frame", nil, holder)
	right:SetPoint("TOPLEFT", holder, "TOPLEFT", LEFT_WIDTH + 12, -RIGHT_TOP)
	right:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
	self.right = right

	local summary = right:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	summary:SetPoint("TOPLEFT", 4, 0)
	summary:SetPoint("RIGHT", right, "RIGHT", -4, 0)
	summary:SetJustifyH("LEFT")
	summary:SetSpacing(3)
	self.summary = summary

	self.subs, self.subButtons = {}, {}
	local previous
	for _, key in ipairs(SUBTABS) do
		local button = ns.Button(right, SUBTAB_TITLES[key], 90)
		if previous then
			button:SetPoint("LEFT", previous, "RIGHT", 4, 0)
		else
			button:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -36)
		end
		button:SetScript("OnClick", function()
			ns.db.window.raidsSub = key
			ns.Window:Refresh()
		end)
		self.subButtons[key] = button
		previous = button
		self.subs[key] = self:CreateSub(right, key)
	end
	self.benchControls = self:CreateBenchControls(self.subs.bench)

	local missing = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	missing:SetPoint("TOPLEFT", 4, -4)
	missing:SetText("Install SoTRaid (SoT Companion) to record raids.")
	self.missing = missing

	self:CreateRaidControls(holder)
	self.holder = holder
	return holder
end

-- Window.lua ns.FitTable: the raid list down the left, the right tables
-- over the rest.
function Tab:Fit(width, height)
	ns.FitST(self.left, LEFT_WIDTH, height - 50 - 4)
	local rightWidth = width - LEFT_WIDTH - 12
	local rightHeight = height - RIGHT_TOP
	for key, sub in pairs(self.subs) do
		ns.FitST(sub.st, rightWidth, rightHeight - SUB_TOP - 4 - (key == "bench" and BENCH_BOTTOM or 0))
	end
end
