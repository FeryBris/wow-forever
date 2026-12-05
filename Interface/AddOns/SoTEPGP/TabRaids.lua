-- Raids tab: what SoTRaid recorded (SoTRaidDB.current and .records). A row
-- click shows the raid's bosses, bench and loot below the table.

local _, ns = ...

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.raids = Tab

local ROWS = 14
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
	for name in pairs(raid.bench or {}) do
		bench[#bench + 1] = name
	end
	table.sort(bench)
	lines[#lines + 1] = "|cffffd100Bench:|r " .. (#bench > 0 and table.concat(bench, ", ") or "nobody")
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
	self.details:SetText(self:Details(self.selected))
end

function Tab:Status()
	local list = raids()
	if not list then
		return "SoTRaid isn't installed."
	end
	local current = SoTRaidDB.current
	return current and ("Recording " .. tostring(current.zone) .. ". /sotraid bench add First Last, /sotraid end")
		or "Not recording. A raid starts by itself in a raid group inside a raid instance."
end

function Tab:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")
	local st = ST:CreateST(COLS, ROWS, 16, nil, holder)
	st.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -24)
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

	self.holder, self.st = holder, st
	return holder
end
