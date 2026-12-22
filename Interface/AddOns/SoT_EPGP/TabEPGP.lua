-- EPGP tab: standings of every guild member (and anyone with rows), with
-- officer controls to give EP / GP by hand.

local _, ns = ...
local L = _G.SoT.L

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.epgp = Tab

local ROWS = 18 -- until the window fits it (Window.lua ns.FitTable)
Tab.BOTTOM = 80 -- officer controls

-- Names in class colours; EP green, GP orange, PR gold; nothing yet: grey.
local EP_COLOR = { r = 0.3, g = 0.9, b = 0.3, a = 1 }
local GP_COLOR = { r = 1, g = 0.55, b = 0.2, a = 1 }
local PR_COLOR = { r = 1, g = 0.82, b = 0, a = 1 }
local NEGATIVE = { r = 1, g = 0.3, b = 0.3, a = 1 } -- below zero, in any column

local function color(value, empty, normal)
	if value < 0 then
		return NEGATIVE
	end
	return empty and ns.GREY or normal
end

-- Rank sorts by its index (guild master first) and shows the rank's name.
local function rankCell(_, cellFrame, data, _, _, realrow, _, fShow)
	local row = fShow and realrow and data[realrow]
	cellFrame.text:SetText(row and row.rankName or "")
	cellFrame.text:SetTextColor(0.8, 0.8, 0.8, 1)
end

-- Default order: PR (high first), then EP (high), GP (low), rank (guild
-- master first), name. sortnext is the tie-break column; lib-st sorts it in
-- its defaultsort direction.
local COLS = {
	{ name = L("Name"), width = 220, defaultsort = ST.SORT_ASC },
	{ name = L("Rank"), width = 160, DoCellUpdate = rankCell, defaultsort = ST.SORT_ASC, sortnext = 1 },
	{ name = "EP", width = 90, align = "RIGHT", defaultsort = ST.SORT_DSC, sortnext = 4 },
	{ name = "GP", width = 90, align = "RIGHT", defaultsort = ST.SORT_ASC, sortnext = 2 },
	{ name = "PR", width = 90, align = "RIGHT", sort = ST.SORT_DSC, defaultsort = ST.SORT_DSC, sortnext = 3 },
}

-- The tab's own choices, kept per account (not synced): max level on by default.
function Tab:Options()
	ns.db.window = ns.db.window or {}
	local options = ns.db.window
	if options.maxOnly == nil then
		options.maxOnly = true
	end
	options.raidOnly = options.raidOnly or false
	return options
end

function Tab:Data()
	local options = self:Options()
	local inRaid
	if options.raidOnly and IsInRaid() then
		local _, seen = ns.LootCouncil:RaidMembers()
		inRaid = seen
	end
	-- Every guild member (0 / 0 until they have rows), plus anyone outside
	-- the guild who has rows (a pug, someone who left).
	local standings = ns.Ledger:Standings()
	local roster = ns.GuildRoster()
	local names = {}
	for name, member in pairs(roster) do
		names[name] = member
	end
	local maxLevel = options.maxOnly and ns.MaxLevel() or nil
	for name in pairs(standings) do
		if names[name] == nil then
			names[name] = false
		end
	end
	local zero = { ep = 0, gp = 0, pr = ns.Ledger:PR(0, 0) }
	local rows = {}
	for name, member in pairs(names) do
		-- Only max level: the level comes from the roster, so players outside
		-- the guild aren't shown then.
		if (not inRaid or inRaid[name]) and (not maxLevel or (member and member.level == maxLevel)) then
			-- A linked alt shows its main's standing, the main in brackets.
			local main = ns.MainOf(name)
			local s = standings[main] or zero
			local empty = s.ep == 0 and s.gp == 0
			rows[#rows + 1] = {
				name = name,
				rankName = member and member.rankName or "",
				cols = {
					{
						value = main ~= name and (name .. " (" .. main .. ")") or name,
						color = ns.ClassColor(member and member.classFile) or ns.GREY,
					},
					{ value = member and member.rankIndex or 99 },
					{ value = s.ep, color = color(s.ep, empty, EP_COLOR) },
					{ value = s.gp, color = color(s.gp, empty, GP_COLOR) },
					{ value = tonumber(string.format("%.2f", s.pr)), color = color(s.pr, empty, PR_COLOR) },
				},
			}
		end
	end
	return rows
end

function Tab:Refresh()
	if self.st then
		self.st:SetData(self:Data())
		self.controls:SetShown(ns.IsOfficer())
		self.maxOnly:SetChecked(self:Options().maxOnly) -- the Attendance tab shares it
	end
end

function Tab:Status()
	local settings = ns.Settings()
	return string.format(L("PR = EP / (GP + %d)   min EP %d   decay %d %%   boss EP %d   bench %d %%   |   %s"),
		settings.baseGP, settings.minEP, settings.decayPct, settings.bossEP, settings.benchPct, ns.Sync:StatusText())
end

local HISTORY = 10

-- Hover on a row: the main's last rows (what /sot epgp <name> prints).
function Tab:HistoryTooltip(owner, name)
	local main = ns.MainOf(name)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddLine(main ~= name and string.format(L("%s - alt of %s"), name, main) or name)
	local rows = ns.Ledger:Recent(main, HISTORY + 1, true)
	for i = 1, math.min(#rows, HISTORY) do
		local row = rows[i]
		local what = row.link or row.reason or row.boss or row.kind or ""
		if row.char and row.char ~= main then
			what = what .. " (" .. row.char .. ")"
		end
		local amounts = {}
		if row.ep ~= 0 then
			amounts[#amounts + 1] = string.format("|cff4de64d%+d EP|r", row.ep)
		end
		if row.gp ~= 0 then
			amounts[#amounts + 1] = string.format("|cffff8c33%+d GP|r", row.gp)
		end
		GameTooltip:AddDoubleLine(date("%m-%d %H:%M", row.t) .. "  " .. what, table.concat(amounts, " "),
			0.85, 0.85, 0.85, 1, 1, 1)
	end
	if #rows == 0 then
		GameTooltip:AddLine(L("No EPGP yet"), 0.55, 0.55, 0.55)
	elseif #rows > HISTORY then
		GameTooltip:AddLine(L("Older: the Logs tab"), 0.55, 0.55, 0.55)
	end
	_G.SoT.TipFonts(GameTooltip)
	GameTooltip:Show()
end

-- Officer controls: a row click fills in the player.
function Tab:CreateControls(holder, st)
	local c = CreateFrame("Frame", nil, holder)
	c:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 4)
	c:SetSize(500, 70)

	local player = ns.NameBox(c, 160, L("Player"))
	player:SetPoint("TOPLEFT", 6, -14)
	local amount = ns.EditBox(c, 60, L("Amount"))
	amount:SetPoint("LEFT", player, "RIGHT", 12, 0)
	local reason = ns.EditBox(c, 180, L("Reason"))
	reason:SetPoint("LEFT", amount, "RIGHT", 12, 0)
	ns.TabOrder(player, amount, reason)

	local function values()
		local n = tonumber(amount:GetText())
		if not n or n == 0 then
			ns.Print(L("enter an amount (negative takes away)."))
			return nil
		end
		local text = reason:GetText()
		return math.floor(n), text ~= "" and text or "Manual"
	end

	local function toPlayer(kind)
		local name = ns.CanonicalName(player:GetText():match("^%s*(.-)%s*$")) or ""
		local n, why = values()
		if not n then
			return
		end
		if name == "" then
			ns.Print(L("pick a player: click their row or type the name."))
			return
		end
		local row = ns.Ledger:Adjust(name, kind == "ep" and n or 0, kind == "gp" and n or 0, why)
		ns.Announce("action", "%s: %+d %s (%s).", row.name, n, kind:upper(), why)
	end

	local epPlayer = ns.Button(c, L("EP to player"), 110)
	epPlayer:SetPoint("TOPLEFT", player, "BOTTOMLEFT", -4, -10)
	epPlayer:SetScript("OnClick", function()
		toPlayer("ep")
	end)
	local gpPlayer = ns.Button(c, L("GP to player"), 110)
	gpPlayer:SetPoint("LEFT", epPlayer, "RIGHT", 6, 0)
	gpPlayer:SetScript("OnClick", function()
		toPlayer("gp")
	end)
	local epRaid = ns.Button(c, L("EP to raid"), 110)
	epRaid:SetPoint("LEFT", gpPlayer, "RIGHT", 6, 0)
	epRaid:SetScript("OnClick", function()
		local n, why = values()
		if not n then
			return
		end
		if not IsInRaid() then
			ns.Print(L("you're not in a raid."))
			return
		end
		local members, inGroup = ns.LootCouncil:RaidMembers()
		for _, name in ipairs(ns.LootCouncil:Bench(inGroup)) do
			members[#members + 1] = name
		end
		local added = ns.Ledger:AwardEP(members, n, "ep", ns.Ledger:NewId("ep"), { reason = why })
		ns.Announce("action", "%+d EP to %d players (%s).", n, #added, why)
	end)
	epRaid:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L("Everyone in the raid group, and the bench."), 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	epRaid:SetScript("OnLeave", GameTooltip_Hide)

	st:RegisterEvents({
		OnClick = function(_, _, data, _, _, realrow)
			if realrow and data[realrow] then
				player:SetText(data[realrow].name)
			end
			return false -- let the table select / sort as usual
		end,
		OnEnter = function(rowFrame, _, data, _, _, realrow)
			if realrow and data[realrow] then
				Tab:HistoryTooltip(rowFrame, data[realrow].name)
			end
			return false
		end,
		OnLeave = function()
			GameTooltip:Hide()
			return false
		end,
	})
	return c
end

function Tab:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")
	local options = self:Options()

	local maxOnly = ns.CheckBox(holder, L("Only max level"), options.maxOnly, function(value)
		options.maxOnly = value
		ns.Window:Refresh()
	end)
	maxOnly:SetPoint("TOPLEFT", 0, -4)
	self.maxOnly = maxOnly
	local raidOnly = ns.CheckBox(holder, L("Only the raid"), options.raidOnly, function(value)
		options.raidOnly = value
		ns.Window:Refresh()
	end)
	raidOnly:SetPoint("LEFT", maxOnly, "RIGHT", 130, 0)

	local st = ST:CreateST(COLS, ROWS, 16, nil, holder)
	st.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -50)
	self.controls = self:CreateControls(holder, st)
	self.holder, self.st = holder, st
	return holder
end
