-- EPGP tab: standings of every guild member (and anyone with rows), with
-- officer controls to give EP / GP by hand.

local _, ns = ...

local ST = LibStub("ScrollingTable")

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.epgp = Tab

local ROWS = 18

-- Names in class colours; EP green, GP orange, PR gold; nothing yet: grey.
local EP_COLOR = { r = 0.3, g = 0.9, b = 0.3, a = 1 }
local GP_COLOR = { r = 1, g = 0.55, b = 0.2, a = 1 }
local PR_COLOR = { r = 1, g = 0.82, b = 0, a = 1 }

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
	{ name = "Name", width = 170, defaultsort = ST.SORT_ASC },
	{ name = "Rank", width = 120, DoCellUpdate = rankCell, defaultsort = ST.SORT_ASC, sortnext = 1 },
	{ name = "EP", width = 70, align = "RIGHT", defaultsort = ST.SORT_DSC, sortnext = 4 },
	{ name = "GP", width = 70, align = "RIGHT", defaultsort = ST.SORT_ASC, sortnext = 2 },
	{ name = "PR", width = 70, align = "RIGHT", sort = ST.SORT_DSC, defaultsort = ST.SORT_DSC, sortnext = 3 },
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
	local names, ranks, levels = {}, {}, {}
	local maxLevel = options.maxOnly and ns.MaxLevel() or nil
	-- GetGuildRosterInfo: name, rankName, rankIndex, level, ..., classFile (11th) - measured by SoTGuildSync.
	for i = 1, GetNumGuildMembers() or 0 do
		local member, rankName, rankIndex, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
		if member and not ns.IsSecret(member) then
			local short = ns.ShortName(member)
			if not ns.IsSecret(level) then
				levels[short] = level
			end
			names[short] = (not ns.IsSecret(classFile) and classFile) or false
			if not ns.IsSecret(rankName, rankIndex) then
				ranks[short] = { name = rankName, index = rankIndex }
			end
		end
	end
	for name in pairs(standings) do
		if names[name] == nil then
			names[name] = false
		end
	end
	local zero = { ep = 0, gp = 0, pr = ns.Ledger:PR(0, 0) }
	local rows = {}
	for name, classFile in pairs(names) do
		-- Only max level: the level comes from the roster, so players outside
		-- the guild aren't shown then.
		if (not inRaid or inRaid[name]) and (not maxLevel or levels[name] == maxLevel) then
			local s = standings[name] or zero
			local empty = s.ep == 0 and s.gp == 0
			local rank = ranks[name]
			rows[#rows + 1] = {
				name = name,
				rankName = rank and rank.name or "",
				cols = {
					{ value = name, color = ns.ClassColor(classFile) or ns.GREY },
					{ value = rank and rank.index or 99 },
					{ value = s.ep, color = empty and ns.GREY or EP_COLOR },
					{ value = s.gp, color = empty and ns.GREY or GP_COLOR },
					{ value = tonumber(string.format("%.2f", s.pr)), color = empty and ns.GREY or PR_COLOR },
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
	end
end

function Tab:Status()
	local settings = ns.Settings()
	return string.format("PR = EP / (GP + %d)   min EP %d   decay %d %%   boss EP %d   bench %d %%",
		settings.baseGP, settings.minEP, settings.decayPct, settings.bossEP, settings.benchPct)
end

-- Officer controls: a row click fills in the player.
function Tab:CreateControls(holder, st)
	local c = CreateFrame("Frame", nil, holder)
	c:SetPoint("TOPLEFT", st.frame, "BOTTOMLEFT", 0, -12)
	c:SetSize(500, 70)

	local player = ns.EditBox(c, 160, "Player")
	player:SetPoint("TOPLEFT", 6, -14)
	local amount = ns.EditBox(c, 60, "Amount")
	amount:SetPoint("LEFT", player, "RIGHT", 12, 0)
	local reason = ns.EditBox(c, 180, "Reason")
	reason:SetPoint("LEFT", amount, "RIGHT", 12, 0)

	local function values()
		local n = tonumber(amount:GetText())
		if not n or n == 0 then
			ns.Print("enter an amount (negative takes away).")
			return nil
		end
		local text = reason:GetText()
		return math.floor(n), text ~= "" and text or "Manual"
	end

	local function toPlayer(kind)
		local name = player:GetText()
		local n, why = values()
		if not n then
			return
		end
		if name == "" then
			ns.Print("pick a player: click their row or type the name.")
			return
		end
		local row = ns.Ledger:Adjust(name, kind == "ep" and n or 0, kind == "gp" and n or 0, why)
		ns.Print("%s: %+d %s (%s).", row.name, n, kind:upper(), why)
	end

	local epPlayer = ns.Button(c, "EP to player", 110)
	epPlayer:SetPoint("TOPLEFT", player, "BOTTOMLEFT", -4, -10)
	epPlayer:SetScript("OnClick", function()
		toPlayer("ep")
	end)
	local gpPlayer = ns.Button(c, "GP to player", 110)
	gpPlayer:SetPoint("LEFT", epPlayer, "RIGHT", 6, 0)
	gpPlayer:SetScript("OnClick", function()
		toPlayer("gp")
	end)
	local epRaid = ns.Button(c, "EP to raid", 110)
	epRaid:SetPoint("LEFT", gpPlayer, "RIGHT", 6, 0)
	epRaid:SetScript("OnClick", function()
		local n, why = values()
		if not n then
			return
		end
		if not IsInRaid() then
			ns.Print("you're not in a raid.")
			return
		end
		local members, inGroup = ns.LootCouncil:RaidMembers()
		for _, name in ipairs(ns.LootCouncil:Bench(inGroup)) do
			members[#members + 1] = name
		end
		local added = ns.Ledger:AwardEP(members, n, "ep", ns.Ledger:NewId("ep"), { reason = why })
		ns.Print("%+d EP to %d players (%s).", n, #added, why)
	end)
	epRaid:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Everyone in the raid group, and the bench (/sotraid bench).", 1, 1, 1, 1, true)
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
	})
	return c
end

function Tab:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")
	local options = self:Options()

	local maxOnly = ns.CheckBox(holder, "Only max level", options.maxOnly, function(value)
		options.maxOnly = value
		ns.Window:Refresh()
	end)
	maxOnly:SetPoint("TOPLEFT", 0, -4)
	local raidOnly = ns.CheckBox(holder, "Only the raid", options.raidOnly, function(value)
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
