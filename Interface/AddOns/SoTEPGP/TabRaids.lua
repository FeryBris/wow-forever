-- Raids tab: what SoTRaid recorded (SoTRaidDB.current and .records). A row
-- click shows the raid's bosses, bench and loot below the table (the raid
-- being recorded until then). While recording, the bench can be edited
-- here: raid groups 7 and 8 (SoTRaid's bench groups) put people on it by
-- themselves and they stay on it after leaving; SoTEPGP gives the bench its
-- bench % of boss EP.

local _, ns = ...

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.raids = Tab

local ROWS = 12 -- until the window fits it (Window.lua ns.FitTable)
Tab.BOTTOM = 160 -- the details text and the bench row
local RECORDING = { r = 0.3, g = 0.9, b = 0.3, a = 1 }

local COLS = {
	{ name = "Date", width = 130, sort = ST.SORT_DSC, defaultsort = ST.SORT_DSC },
	{ name = "Raid", width = 260 },
	{ name = "Size", width = 110 },
	{ name = "Players", width = 75, align = "RIGHT" },
	{ name = "Bosses", width = 75, align = "RIGHT" },
	{ name = "Items", width = 75, align = "RIGHT" },
	{ name = "", width = 90, align = "CENTER" },
}

local function count(t)
	local n = 0
	for _ in pairs(t or {}) do
		n = n + 1
	end
	return n
end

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

function Tab:Data()
	local rows = {}
	for _, raid in ipairs(raids() or {}) do
		local recording = SoTRaidDB.current == raid
		rows[#rows + 1] = {
			raid = raid,
			cols = {
				{ value = date("%Y-%m-%d %H:%M", raid.start) },
				{ value = raid.zone or "?" },
				{ value = raid.difficulty or "" },
				{ value = count(raid.players) },
				{ value = #(raid.bosses or {}) },
				{ value = #(raid.loot or {}) },
				{ value = recording and "recording" or "", color = RECORDING },
			},
		}
	end
	return rows
end

local function minutes(seconds)
	return string.format("%d h %02d min", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
end

function Tab:Details(raid)
	if not raid then
		return "Click a raid for its bosses, bench and loot."
	end
	local lines = {}
	local finish = raid.finish or raid.lastSeen or raid.start
	lines[#lines + 1] = string.format("|cffffd100%s|r  %s - %s  (%s)", tostring(raid.zone),
		date("%Y-%m-%d %H:%M", raid.start), date("%H:%M", finish), minutes(finish - raid.start))
	local bosses = {}
	for _, boss in ipairs(raid.bosses or {}) do
		bosses[#bosses + 1] = string.format("%s %s", date("%H:%M", boss.t), tostring(boss.name))
	end
	lines[#lines + 1] = "|cffffd100Bosses:|r " .. (#bosses > 0 and table.concat(bosses, ", ") or "none")
	local bench = {}
	local _, inGroup = ns.LootCouncil:RaidMembers()
	local recording = SoTRaidDB.current == raid
	for name in pairs(raid.bench or {}) do
		-- while recording: grey = not in the group any more
		bench[#bench + 1] = (recording and not inGroup[name]) and ("|cff8c8c8c" .. name .. "|r") or name
	end
	table.sort(bench, function(a, b)
		return a:gsub("|c%x+", "") < b:gsub("|c%x+", "")
	end)
	lines[#lines + 1] = string.format("|cffffd100Bench (%d):|r %s", #bench,
		#bench > 0 and table.concat(bench, ", ") or "nobody")
	local loot = {}
	for _, item in ipairs(raid.loot or {}) do
		loot[#loot + 1] = string.format("%s (%s)", item.link or item.name or tostring(item.id), tostring(item.looter))
	end
	lines[#lines + 1] = "|cffffd100Loot:|r " .. (#loot > 0 and table.concat(loot, ", ") or "none")
	return table.concat(lines, "\n")
end

function Tab:Refresh()
	if not self.st then
		return
	end
	local list = raids()
	self.missing:SetShown(list == nil)
	self.st:SetData(self:Data())
	local current = list and SoTRaidDB.current
	if not self.selected or (self.selected.finish == nil and self.selected ~= current) then
		self.selected = current -- the raid being recorded, until a row is clicked
	end
	self.details:SetText(self:Details(self.selected))
	self.benchControls:SetShown(current ~= nil)
	self.startControls:SetShown(list ~= nil and current == nil)
	self.raidControls:SetShown(current ~= nil)
	local groups = SoTRaidDB and SoTRaidDB.settings and SoTRaidDB.settings.benchGroups or {}
	self.benchHint:SetText(#groups > 0 and ("Raid groups " .. table.concat(groups, " and ")
		.. " are the bench by themselves (/sotraid benchgroups).") or "No bench groups (/sotraid benchgroups 7 8).")
end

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
	start:SetSize(600, 46)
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
	running:SetSize(600, 46)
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
	endButton:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -8, -16)
	endButton:SetScript("OnClick", function()
		local raid = SoTRaidDB.current
		StaticPopup_Show("SOTEPGP_END_RAID", raid and tostring(raid.zone) or "")
	end)
	self.startControls, self.raidControls = start, running
end

-- Bench by hand, for the raid being recorded: someone outside the group.
-- (The bench groups need nothing; moving a player out of them takes them off.)
function Tab:CreateBenchControls(holder)
	local c = CreateFrame("Frame", nil, holder)
	c:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 4)
	c:SetSize(600, 50)
	local name = ns.EditBox(c, 160, "Bench: First Last")
	name:SetPoint("BOTTOMLEFT", 8, 4)

	local function change(add)
		local raid = SoTRaidDB and SoTRaidDB.current
		local who = ns.CanonicalName(name:GetText())
		if not raid or who == "" then
			ns.Print("type the player's name first.")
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
	local hint = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	hint:SetPoint("LEFT", remove, "RIGHT", 10, 0)
	self.benchHint = hint
	return c
end

function Tab:Status()
	local list = raids()
	if not list then
		return "SoTRaid isn't installed."
	end
	local current = SoTRaidDB.current
	return current and ("Recording " .. tostring(current.zone)
		.. (current.manual and " (started by hand: ends with End raid)." or ". Ends by itself after 30 min outside."))
		or "Not recording. A raid starts by itself in a raid group inside a raid instance, or with Start raid."
end

function Tab:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")
	local st = ST:CreateST(COLS, ROWS, 16, nil, holder)
	st.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -50)
	st:RegisterEvents({
		OnClick = function(_, _, data, _, _, realrow)
			if realrow and data[realrow] then
				Tab.selected = data[realrow].raid
				Tab.details:SetText(Tab:Details(Tab.selected))
			end
			return false
		end,
	})

	local details = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	details:SetPoint("TOPLEFT", st.frame, "BOTTOMLEFT", 4, -12)
	details:SetPoint("RIGHT", holder, "RIGHT", -8, 0)
	details:SetJustifyH("LEFT")
	details:SetJustifyV("TOP")
	details:SetSpacing(3)
	self.details = details

	local missing = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	missing:SetPoint("TOPLEFT", 4, -4)
	missing:SetText("Install SoTRaid (SoT Companion) to record raids.")
	self.missing = missing
	self.benchControls = self:CreateBenchControls(holder)
	self:CreateRaidControls(holder)

	self.holder, self.st = holder, st
	return holder
end
