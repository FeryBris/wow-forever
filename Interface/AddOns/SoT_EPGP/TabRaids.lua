-- Raids tab, laid out like HeadCount's window: the raids SoTRaid recorded
-- (SoTDB.raid.current and .records) on the left; the selected raid on the
-- right with its own tabs Players | Bench | Bosses | Loot.
--
--   Players: raid list / bench / offline time (HeadCount's Raid list, Wait
--            list and Offline segments), when they came and went, how many
--            kills they were in. Hover: their loot.
--   Bench:   SoTRaid's bench list. Raid groups 7 and 8 (the
--            settings) put people on it by themselves and they stay on
--            it after leaving; SoTEPGP gives the bench its bench % of boss
--            EP. While recording, Add / Remove for people outside the group.
--   Bosses:  kills and who was there (hover).
--   Loot:    what dropped (and awards by hand), hover for the item.
--
-- Under each table a row to add to the selected raid (being recorded or
-- stored; stored ones are re-exported): a player for the whole raid, the
-- bench, a boss kill at a time (an officer gives boss EP to who was there
-- then, and the bench), an item that dropped. GP for an item: the Loot tab.
--
-- At the top: Start raid (by hand) or, while recording, End raid.

local _, ns = ...
local L = _G.SoT.L

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.raids = Tab

local LEFT_WIDTH = 380
local RIGHT_TOP = 44 -- the right side's top, from the tab's top (under End raid)
local SUB_TOP = 80 -- the right tables' frame top, from the right side's top
local FORM_BOTTOM = 54 -- the add row under each table
local SUBTABS = { "players", "bench", "bosses", "loot" }
local SUBTAB_TITLES = { players = L("Players"), bench = L("Bench"), bosses = L("Bosses"), loot = L("Loot") }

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
	{ name = L("Date"), width = 110, sort = ST.SORT_DSC, defaultsort = ST.SORT_DSC },
	{ name = L("Raid"), width = 160 },
	{ name = L("Players"), width = 50, align = "RIGHT" },
	{ name = "", width = 60, align = "CENTER" },
}

local SUB_COLS = {
	players = {
		{ name = L("Name"), width = 140, defaultsort = ST.SORT_ASC },
		{ name = L("Raid"), width = 60, align = "RIGHT", DoCellUpdate = durationCell, sort = ST.SORT_DSC,
			defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = L("Bench"), width = 60, align = "RIGHT", DoCellUpdate = durationCell, defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = L("Offline"), width = 60, align = "RIGHT", DoCellUpdate = durationCell, defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = L("Came"), width = 55, align = "CENTER", DoCellUpdate = clockCell, defaultsort = ST.SORT_ASC, sortnext = 1 },
		{ name = L("Left"), width = 55, align = "CENTER", DoCellUpdate = clockCell, defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = L("Bosses"), width = 50, align = "RIGHT", defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = L("Items"), width = 45, align = "RIGHT", defaultsort = ST.SORT_DSC, sortnext = 1 },
	},
	bench = {
		{ name = L("Name"), width = 160, defaultsort = ST.SORT_ASC },
		{ name = L("Bench time"), width = 80, align = "RIGHT", DoCellUpdate = durationCell, sort = ST.SORT_DSC,
			defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = L("Raid time"), width = 80, align = "RIGHT", DoCellUpdate = durationCell, defaultsort = ST.SORT_DSC, sortnext = 1 },
		{ name = L("Now"), width = 140 },
	},
	bosses = {
		{ name = L("Time"), width = 60, DoCellUpdate = clockCell, sort = ST.SORT_ASC, defaultsort = ST.SORT_ASC },
		{ name = L("Boss"), width = 260 },
		{ name = L("Players"), width = 70, align = "RIGHT" },
	},
	loot = {
		{ name = L("Time"), width = 55, DoCellUpdate = clockCell, sort = ST.SORT_ASC, defaultsort = ST.SORT_ASC },
		{ name = L("Item"), width = 200, DoCellUpdate = linkCell },
		{ name = L("Looter"), width = 130 },
		{ name = L("From"), width = 130 },
	},
}

-- Data ---------------------------------------------------------------------

local function raids()
	local db = SoTDB.raid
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

-- The class SoTRaid saw, else the guild roster's (players benched or added
-- by hand, looters who left).
local function classColor(raid, name)
	local player = raid.players and raid.players[name]
	local member = name and ns.GuildRoster()[name]
	return ns.ClassColor(player and player.class) or ns.ClassColor(member and member.classFile) or WHITE
end

function Tab:LeftData()
	local rows = {}
	for _, raid in ipairs(raids() or {}) do
		local recording = SoTDB.raid.current == raid
		rows[#rows + 1] = {
			raid = raid,
			cols = {
				{ value = date("%Y-%m-%d %H:%M", raid.start) },
				{ value = raid.zone or "?" },
				{ value = ns.Count(raid.players) },
				{ value = recording and L("recording") or (raid.manual and L("by hand") or ""),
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
	local recording = SoTDB.raid.current == raid
	local inGroup = {}
	if recording then
		local _, seen = ns.LootCouncil:RaidMembers()
		inGroup = seen
	end
	local rows = {}
	for name in pairs(raid.bench or {}) do
		local player = raid.players and raid.players[name]
		local t = player and times(player) or { raid = 0, bench = 0 }
		local now = ""
		if recording then
			local group = inGroup[name]
			if type(group) == "number" then
				now = L("in group ") .. group
			else
				now = L("not in the group")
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
			item = item,
			link = item.link or item.name or tostring(item.id),
			cols = {
				{ value = item.t or 0, color = WHITE },
				{ value = item.name or "" },
				{ value = tostring(item.looter), color = classColor(raid, item.looter) },
				{ value = item.awardId and string.format(L("%s (by hand)"), tostring(item.source)) or tostring(item.source),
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
		return ""
	end
	local finish = raid.finish or raid.lastSeen or raid.start
	-- Wipes: SoTRaid's pulls that ended without a kill (0.8.0+).
	local wipes = 0
	for _, pull in ipairs(raid.pulls or {}) do
		if pull.success == false then
			wipes = wipes + 1
		end
	end
	return string.format("|cffffd100%s|r%s  %s  %s - %s (%s)\n" .. L("%d players, %d on the bench, %d bosses, %d wipes, %d items") .. "%s",
		tostring(raid.zone), raid.kind == "dungeon" and "  |cff9d9d9d(dungeon)|r" or "", tostring(raid.difficulty or ""),
		date("%Y-%m-%d %H:%M", raid.start), date("%H:%M", finish), hm(finish - raid.start), ns.Count(raid.players),
		ns.Count(raid.bench), #(raid.bosses or {}), wipes, #(raid.loot or {}),
		raid == SoTDB.raid.current and "  |cff4ce64c" .. L("recording") .. "|r" or "")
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
	for key, form in pairs(self.forms) do
		form:SetShown(key == sub and raid ~= nil)
	end
end

function Tab:Refresh()
	if not self.left then
		return
	end
	local list = raids()
	local current = list and SoTDB.raid.current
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
	local found
	for i, row in ipairs(self.left.data) do
		if row.raid == self.selected then
			found = i
		end
	end
	-- Nothing selected (or it was pruned): the top raid of the list.
	if not found and self.left.filtered and self.left.filtered[1] then
		found = self.left.filtered[1]
		self.selected = self.left.data[found].raid
	end
	if found then
		self.left:SetSelection(found)
	else
		self.selected = nil
	end
	self:RefreshRight()
end

function Tab:Status()
	local list = raids()
	if not list then
		return L("SoT isn't loaded.")
	end
	if self:Sub() == "bench" then
		local groups = SoTDB.raid.settings and SoTDB.raid.settings.benchGroups or {}
		return #groups > 0 and (L("Bench groups: ") .. table.concat(groups, ", "))
			or L("No bench groups")
	end
	local current = SoTDB.raid.current
	return current and (L("Recording ") .. tostring(current.zone)
		.. (current.manual and L(", started by hand") or ""))
		or L("Not recording")
end

-- Controls -------------------------------------------------------------------

StaticPopupDialogs.SOTEPGP_END_RAID = {
	text = L("End the raid %s?\nIt is saved for SoT Companion; a new one starts by itself in a raid instance."),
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
-- Recording: End raid.
function Tab:CreateRaidControls(holder)
	local start = CreateFrame("Frame", nil, holder)
	start:SetPoint("TOPLEFT", 0, 0)
	start:SetSize(600, 30)
	local raidName = ns.RaidBox(start, 200, L("Raid name (empty: the zone you're in)"))
	raidName:SetPoint("TOPLEFT", 8, -18)
	local startButton = ns.Button(start, L("Start raid"), 110)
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
	local endButton = ns.Button(running, L("End raid"), 100)
	endButton:SetPoint("TOPRIGHT", running, "TOPRIGHT", -8, -16)
	endButton:SetScript("OnClick", function()
		local raid = SoTDB.raid.current
		StaticPopup_Show("SOTEPGP_END_RAID", raid and tostring(raid.zone) or "")
	end)
	self.startControls, self.raidControls = start, running
end

-- Add rows -------------------------------------------------------------------

local function trim(text)
	return (text or ""):match("^%s*(.-)%s*$")
end

-- "HH:MM" on the raid's day (after midnight: the next day); empty: nil.
local function parseTime(raid, text)
	local h, m = trim(text):match("^(%d%d?):(%d%d)$")
	if not h then
		return nil
	end
	local day = date("*t", raid.start)
	day.hour, day.min, day.sec = tonumber(h), tonumber(m), 0
	local t = time(day)
	if t < raid.start - 3600 then
		t = t + 86400
	end
	return t
end

local function form(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 4)
	f:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
	f:SetHeight(46)
	return f
end

local function done(ok, err, message)
	if ok then
		ns.Print(message)
		ns.Window:Refresh()
	else
		ns.Print(L("not added: %s."), tostring(err))
	end
end

function Tab:CreatePlayersForm(parent)
	local f = form(parent)
	local name = ns.NameBox(f, 160, L("Player (First Last)"))
	name:SetPoint("BOTTOMLEFT", 8, 4)
	local add = ns.Button(f, L("Add player"), 110)
	add:SetPoint("LEFT", name, "RIGHT", 10, 0)
	add:SetScript("OnClick", function()
		local who = ns.CanonicalName(trim(name:GetText()))
		if not who then
			ns.Print(L("type or pick a player first."))
			return
		end
		local member = ns.GuildRoster()[who]
		local ok, err = SoTRaid_AddPlayer(Tab.selected.id, who, { class = member and member.classFile })
		done(ok, err, string.format(L("%s added for the whole raid."), who))
		if ok then
			name:SetText("")
		end
	end)
	return f
end

function Tab:CreateBenchForm(parent)
	local f = form(parent)
	local name = ns.NameBox(f, 160, L("Bench: First Last"))
	name:SetPoint("BOTTOMLEFT", 8, 4)
	local function change(onBench)
		local who = ns.CanonicalName(trim(name:GetText()))
		if not who then
			ns.Print(L("type or pick a player first (or click them in the list)."))
			return
		end
		local ok, err = SoTRaid_SetBench(Tab.selected.id, who, onBench)
		done(ok, err, string.format(L(onBench and "%s is on the bench." or "%s is off the bench."), who))
		if ok then
			name:SetText("")
		end
	end
	local add = ns.Button(f, L("Add to bench"), 120)
	add:SetPoint("LEFT", name, "RIGHT", 10, 0)
	add:SetScript("OnClick", function()
		change(true)
	end)
	local remove = ns.Button(f, L("Remove from bench"), 140)
	remove:SetPoint("LEFT", add, "RIGHT", 6, 0)
	remove:SetScript("OnClick", function()
		change(false)
	end)
	self.benchName = name
	return f
end

function Tab:CreateBossesForm(parent)
	local f = form(parent)
	local boss = ns.BossBox(f, 200, L("Boss"), function()
		return Tab.selected and Tab.selected.zone
	end)
	boss:SetPoint("BOTTOMLEFT", 8, 4)
	local at = ns.EditBox(f, 60, L("Time HH:MM"))
	at:SetPoint("LEFT", boss, "RIGHT", 12, 0)
	ns.TabOrder(boss, at)
	local add = ns.Button(f, L("Add boss kill"), 120)
	add:SetPoint("LEFT", at, "RIGHT", 10, 0)
	add:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L("Without a time: now (the group as it is) while recording, else the raid's end. ")
			.. L("An officer also gives boss EP to who was in the raid then, and the bench."), 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	add:SetScript("OnLeave", GameTooltip_Hide)
	add:SetScript("OnClick", function()
		local raid = Tab.selected
		-- ":" would break the ledger's boss ids (boss:<boss>:<date>)
		local name = trim(boss:GetText():gsub(":", ""))
		if name == "" then
			ns.Print(L("type the boss's name first."))
			return
		end
		local t = parseTime(raid, at:GetText())
		if trim(at:GetText()) ~= "" and not t then
			ns.Print(L("time as HH:MM, e.g. 21:35."))
			return
		end
		local kill, err = SoTRaid_AddBossAt(raid.id, name, t)
		if not kill then
			done(nil, err)
			return
		end
		boss:SetText("")
		at:SetText("")
		if ns.IsOfficer() then
			if raid == SoTDB.raid.current and not t then
				ns.LootCouncil:AwardBoss(nil, name, kill.difficulty)
			else
				local present, bench = {}, {}
				for _, member in ipairs(kill.players or {}) do
					present[member] = true
				end
				for member in pairs(raid.bench or {}) do
					if not present[member] then
						bench[#bench + 1] = member
					end
				end
				ns.LootCouncil:AwardBoss(nil, name, kill.difficulty, kill.players or {}, bench, kill.t)
			end
		end
		done(true, nil, string.format(L("%s added (%s, %d players)."), name, date("%H:%M", kill.t), #(kill.players or {})))
	end)
	return f
end

function Tab:CreateLootForm(parent)
	local f = form(parent)
	local source -- the "From" box, made below; the item list follows it
	local item = ns.ItemBox(f, 200, L("Item (shift-click, id or pick)"), function()
		return Tab.selected and Tab.selected.zone
	end, function()
		return source and source:GetText()
	end)
	item:SetPoint("BOTTOMLEFT", 8, 4)
	local looter = ns.NameBox(f, 130, L("Looter"))
	looter:SetPoint("LEFT", item, "RIGHT", 12, 0)
	source = ns.BossBox(f, 130, L("From (empty: trash)"), function()
		return Tab.selected and Tab.selected.zone
	end)
	source:SetPoint("LEFT", looter, "RIGHT", 12, 0)
	local at = ns.EditBox(f, 60, L("Time HH:MM"))
	at:SetPoint("LEFT", source, "RIGHT", 12, 0)
	ns.TabOrder(item, looter, source, at)
	local add = ns.Button(f, L("Add loot"), 90)
	add:SetPoint("LEFT", at, "RIGHT", 10, 0)
	add:SetScript("OnClick", function()
		local raid = Tab.selected
		local text = trim(item:GetText())
		local link = text:find("|Hitem:") and text
			or (text ~= "" and select(2, C_Item.GetItemInfo(tonumber(text) or text))) or nil
		if not link then
			ns.Print(L("which item? Shift-click it into the box (or type its id)."))
			return
		end
		if not ns.CanonicalName(trim(looter:GetText())) then
			ns.Print(L("who looted it? Type or pick a name."))
			return
		end
		local t = parseTime(raid, at:GetText())
		if trim(at:GetText()) ~= "" and not t then
			ns.Print(L("time as HH:MM, e.g. 21:35."))
			return
		end
		local loot, err = SoTRaid_AddLoot(raid.id, {
			link = link, looter = trim(looter:GetText()), source = trim(source:GetText()), t = t,
		})
		if loot then
			item:SetText("")
			looter:SetText("")
			at:SetText("")
		end
		done(loot, err, string.format(L("%s added (%s)."), tostring(link), loot and loot.looter or ""))
	end)
	return f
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

-- Right-click menus ----------------------------------------------------------

-- ok, err from SoTRaid; message when it worked.
local function result(ok, err, message)
	if ok then
		if message then
			ns.Print(message)
		end
		ns.Window:Refresh()
	else
		ns.Print(L("not changed: %s."), tostring(err))
	end
end

local function clock(t)
	return t and t > 0 and date("%H:%M", t) or ""
end

-- "HH:MM" -> time on the raid's day; asks again for a wrong one.
local function askTime(raid, title, default, apply)
	ns.Prompt(title .. " (HH:MM)", default, function(text)
		local t = parseTime(raid, text)
		if t then
			apply(t)
		else
			ns.Print(L("time as HH:MM, e.g. 21:35."))
		end
	end)
end

function Tab:RaidMenu(owner, raid)
	local recording = raid == SoTDB.raid.current
	ns.Menu(owner, function(root)
		root:CreateTitle(tostring(raid.zone) .. "  " .. date("%Y-%m-%d", raid.start))
		root:CreateButton(L("Rename..."), function()
			ns.Prompt(L("Raid name"), raid.zone, function(text)
				text = text:match("^%s*(.-)%s*$")
				if text ~= "" then
					result(SoTRaid_EditRaid(raid.id, { zone = text }))
				end
			end)
		end)
		root:CreateDivider()
		root:CreateButton(recording and "|cffff5050" .. L("Stop and delete") .. "|r" or "|cffff5050" .. L("Delete raid") .. "|r", function()
			local text = recording
					and string.format(L("Stop recording %s and delete it?\nNothing of it is saved; EP / GP stay."), tostring(raid.zone))
				or string.format(L("Delete %s (%s) from SoTRaid?\nSoT Companion won't offer it any more; EP / GP stay."),
					tostring(raid.zone), date("%Y-%m-%d %H:%M", raid.start))
			ns.Confirm(text, function()
				if Tab.selected == raid then
					Tab.selected = nil
				end
				result(SoTRaid_EditRaid(raid.id, { removed = true }), nil, string.format(L("%s deleted."), tostring(raid.zone)))
			end)
		end)
		if raid.kind == "dungeon" and SoTRaid_RemoveDungeonRuns then
			local count = 0
			for _, other in ipairs(raids() or {}) do
				if other.kind == "dungeon" then
					count = count + 1
				end
			end
			root:CreateButton("|cffff5050" .. string.format(L("Delete all dungeon runs (%d)"), count) .. "|r", function()
				ns.Confirm(string.format(L("Delete all %d dungeon runs from SoTRaid?\nSoTRaid records guild raids only now."), count),
					function()
						if Tab.selected and Tab.selected.kind == "dungeon" then
							Tab.selected = nil
						end
						result(true, nil, string.format(L("%d dungeon runs deleted."), SoTRaid_RemoveDungeonRuns()))
					end)
			end)
		end
	end)
end

function Tab:RowMenu(key, owner, row)
	local raid = self.selected
	if not raid or not SoTRaid_EditRaid then
		return
	end
	ns.Menu(owner, function(root)
		if key == "players" then
			local player = raid.players[row.name]
			local came, left = math.huge, 0
			for _, segment in ipairs(player and player.segments or {}) do
				came, left = math.min(came, segment.s), math.max(left, segment.e)
			end
			root:CreateTitle(row.name)
			root:CreateButton(L("Times..."), function()
				ns.Prompt(string.format(L("Time in the raid for %s (HH:MM-HH:MM)"), row.name),
					clock(came < math.huge and came or nil) .. "-" .. clock(left), function(text)
						local a, b = text:match("^%s*(%d%d?:%d%d)%s*%-%s*(%d%d?:%d%d)%s*$")
						local s, e = a and parseTime(raid, a), b and parseTime(raid, b)
						if s and e and e < s then
							e = e + 86400
						end
						if not s or not e then
							ns.Print(L("times as HH:MM-HH:MM, e.g. 19:30-23:10."))
							return
						end
						result(SoTRaid_SetPlayerTimes(raid.id, row.name, s, e), nil, row.name .. ": " .. a .. "-" .. b .. ".")
					end)
			end)
			if not raid.bench[row.name] then
				root:CreateButton(L("Put on the bench"), function()
					result(SoTRaid_SetBench(raid.id, row.name, true), nil, string.format(L("%s is on the bench."), row.name))
				end)
			end
			root:CreateDivider()
			root:CreateButton("|cffff5050" .. L("Remove from the raid") .. "|r", function()
				ns.Confirm(string.format(L("Remove %s from %s?"), row.name, tostring(raid.zone)), function()
					result(SoTRaid_RemovePlayer(raid.id, row.name), nil, string.format(L("%s removed."), row.name)
						.. (raid == SoTDB.raid.current and L(" Still in the group: back with the next update.") or ""))
				end)
			end)
		elseif key == "bench" then
			root:CreateTitle(row.name)
			root:CreateButton("|cffff5050" .. L("Remove from the bench") .. "|r", function()
				result(SoTRaid_SetBench(raid.id, row.name, false), nil, string.format(L("%s is off the bench."), row.name))
			end)
		elseif key == "bosses" then
			local boss = row.boss
			root:CreateTitle(tostring(boss.name) .. "  " .. clock(boss.t))
			root:CreateButton(L("Rename..."), function()
				ns.Prompt(L("Boss"), boss.name, function(text)
					text = text:gsub(":", ""):match("^%s*(.-)%s*$")
					if text ~= "" then
						result(SoTRaid_EditBoss(raid.id, boss, { name = text }), nil,
							L("renamed; its boss EP keeps the old name."))
					end
				end)
			end)
			root:CreateButton(L("Time..."), function()
				askTime(raid, L("Time of the kill"), clock(boss.t), function(t)
					result(SoTRaid_EditBoss(raid.id, boss, { t = t }), nil,
						string.format(L("moved to %s; the players are who was in the raid then (boss EP doesn't change)."), clock(t)))
				end)
			end)
			root:CreateDivider()
			root:CreateButton("|cffff5050" .. L("Remove kill") .. "|r", function()
				local rows = ns.IsOfficer() and ns.LootCouncil:BossRows(boss) or {}
				ns.Confirm(string.format(L("Remove the %s kill at %s?%s"), tostring(boss.name), clock(boss.t),
					#rows > 0 and string.format(L("\nIts boss EP is undone too (%d players)."), #rows) or ""), function()
					local ok, err = SoTRaid_EditBoss(raid.id, boss, { removed = true })
					if ok and #rows > 0 then
						for _, ledgerRow in ipairs(rows) do
							ns.Ledger:Undo(ledgerRow.id)
						end
						ns.Announce("undo", "removed the %s kill: boss EP undone for %d players.", tostring(boss.name), #rows)
					end
					result(ok, err, #rows == 0 and string.format(L("%s kill removed."), tostring(boss.name)) or nil)
				end)
			end)
		else
			local item = row.item
			root:CreateTitle(row.link or "?")
			root:CreateButton(L("Looter: ") .. tostring(item.looter) .. "...", function()
				ns.Prompt(L("Looter of ") .. tostring(item.link or item.name), item.looter, function(text)
					result(SoTRaid_EditLoot(raid.id, item, { looter = text:match("^%s*(.-)%s*$") }))
				end)
			end)
			root:CreateButton(L("From: ") .. tostring(item.source) .. "...", function()
				ns.Prompt(L("Dropped by (empty: trash)"), item.source ~= "Trash mob" and item.source or "", function(text)
					result(SoTRaid_EditLoot(raid.id, item, { source = text:match("^%s*(.-)%s*$") }))
				end)
			end)
			root:CreateButton(L("Time..."), function()
				askTime(raid, L("When it dropped"), clock(item.t), function(t)
					result(SoTRaid_EditLoot(raid.id, item, { t = t }))
				end)
			end)
			root:CreateDivider()
			root:CreateButton("|cffff5050" .. L("Remove") .. "|r", function()
				ns.Confirm(string.format(L("Remove %s from the raid's loot?"), tostring(item.link or item.name))
					.. (item.awardId and L("\nIts GP stays: remove the award in the Loot tab.") or ""), function()
					result(SoTRaid_EditLoot(raid.id, item, { removed = true }), nil, L("removed."))
				end)
			end)
		end
	end)
end

function Tab:CreateSub(parent, key)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetAllPoints(parent)
	local st = ST:CreateST(SUB_COLS[key], 20, 16, nil, frame)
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
					GameTooltip:AddLine(L("No loot"), 0.55, 0.55, 0.55)
				end
				_G.SoT.TipFonts(GameTooltip)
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
	-- Right-click: change or remove the row.
	local leftClick = events.OnClick
	events.OnClick = function(rowFrame, cellFrame, data, cols, row, realrow, column, st2, button, ...)
		if button == "RightButton" then
			if realrow and data[realrow] then
				Tab:RowMenu(key, rowFrame, data[realrow])
			end
			return true
		end
		if leftClick then
			return leftClick(rowFrame, cellFrame, data, cols, row, realrow, column, st2, button, ...)
		end
		return false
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
		OnClick = function(rowFrame, _, data, _, _, realrow, _, _, button)
			if realrow and data[realrow] then
				Tab.selected = data[realrow].raid
				Tab:Refresh()
				if button == "RightButton" and SoTRaid_EditRaid then
					Tab:RaidMenu(rowFrame, data[realrow].raid)
				end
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
	self.forms = {
		players = self:CreatePlayersForm(self.subs.players),
		bench = self:CreateBenchForm(self.subs.bench),
		bosses = self:CreateBossesForm(self.subs.bosses),
		loot = self:CreateLootForm(self.subs.loot),
	}

	local missing = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	missing:SetPoint("TOPLEFT", 4, -4)
	missing:SetText(L("SoT isn't loaded: it records the raids."))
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
		ns.FitST(sub.st, rightWidth, rightHeight - SUB_TOP - 4 - FORM_BOTTOM)
	end
end
