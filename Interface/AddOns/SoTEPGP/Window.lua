-- /sotepgp show: standings (Name, EP, GP, PR), optionally only the raid.
-- AceGUI-3.0 and lib-st (ScrollingTable) come with RCLootCouncil.

local _, ns = ...

local AceGUI = LibStub("AceGUI-3.0")
local ST = LibStub("ScrollingTable")

local Window = {}
ns.Window = Window

local ROWS = 20

-- Names in class colours; EP green, GP orange, PR gold; nothing yet: grey.
local GREY = { r = 0.55, g = 0.55, b = 0.55, a = 1 }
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
	{ name = "Name", width = 150, defaultsort = ST.SORT_ASC },
	{ name = "Rank", width = 100, DoCellUpdate = rankCell, defaultsort = ST.SORT_ASC, sortnext = 1 },
	{ name = "EP", width = 60, align = "RIGHT", defaultsort = ST.SORT_DSC, sortnext = 4 },
	{ name = "GP", width = 60, align = "RIGHT", defaultsort = ST.SORT_ASC, sortnext = 2 },
	{ name = "PR", width = 60, align = "RIGHT", sort = ST.SORT_DSC, defaultsort = ST.SORT_DSC, sortnext = 3 },
}

-- The window's own choices, kept per account (not synced): max level on by default.
function Window:Options()
	ns.db.window = ns.db.window or {}
	local options = ns.db.window
	if options.maxOnly == nil then
		options.maxOnly = true
	end
	options.raidOnly = options.raidOnly or false
	return options
end

function Window:Data()
	local inRaid
	if self:Options().raidOnly and IsInRaid() then
		local _, seen = ns.LootCouncil:RaidMembers()
		inRaid = seen
	end
	-- Every guild member (0 / 0 until they have rows), plus anyone outside
	-- the guild who has rows (a pug, someone who left).
	local standings = ns.Ledger:Standings()
	local names = {}
	local ranks = {}
	local levels = {}
	local maxLevel = self:Options().maxOnly and ns.MaxLevel() or nil
	-- GetGuildRosterInfo's 11th return is the class file (measured by SoTGuildSync).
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
			local classColor = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
			local rank = ranks[name]
			rows[#rows + 1] = {
				name = name,
				rankName = rank and rank.name or "",
				cols = {
					{ value = name, color = classColor and { r = classColor.r, g = classColor.g, b = classColor.b, a = 1 } or GREY },
					{ value = rank and rank.index or 99 },
					{ value = s.ep, color = empty and GREY or EP_COLOR },
					{ value = s.gp, color = empty and GREY or GP_COLOR },
					{ value = tonumber(string.format("%.2f", s.pr)), color = empty and GREY or PR_COLOR },
				},
			}
		end
	end
	return rows
end

function Window:Refresh()
	if self.frame then
		self.st:SetData(self:Data())
		local settings = ns.Settings()
		self.frame:SetStatusText(string.format("PR = EP / (GP + %d)   min EP %d   decay %d %%   boss EP %d   bench %d %%",
			settings.baseGP, settings.minEP, settings.decayPct, settings.bossEP, settings.benchPct))
	end
end

-- Our own frames (the table, the officer controls) live on a holder that
-- is moved into each AceGUI window and taken back out when it closes: AceGUI
-- recycles its frames, and anything left on one would show up elsewhere.
local CONTROLS_HEIGHT = 80

local function editBox(parent, width, label)
	local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	box:SetSize(width, 20)
	box:SetAutoFocus(false)
	box:SetScript("OnEscapePressed", box.ClearFocus)
	box:SetScript("OnEnterPressed", box.ClearFocus)
	box.label = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	box.label:SetPoint("BOTTOMLEFT", box, "TOPLEFT", -4, 2)
	box.label:SetText(label)
	return box
end

local function button(parent, text, width)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	return b
end

-- Officer controls: a row click fills in the player.
function Window:CreateControls(holder, st)
	local c = CreateFrame("Frame", nil, holder)
	c:SetPoint("TOPLEFT", st.frame, "BOTTOMLEFT", 0, -12)
	c:SetSize(360, CONTROLS_HEIGHT)

	local player = editBox(c, 140, "Player")
	player:SetPoint("TOPLEFT", 6, -14)
	local amount = editBox(c, 50, "Amount")
	amount:SetPoint("LEFT", player, "RIGHT", 12, 0)
	local reason = editBox(c, 130, "Reason")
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

	local epPlayer = button(c, "EP to player", 105)
	epPlayer:SetPoint("TOPLEFT", player, "BOTTOMLEFT", -4, -10)
	epPlayer:SetScript("OnClick", function()
		toPlayer("ep")
	end)
	local gpPlayer = button(c, "GP to player", 105)
	gpPlayer:SetPoint("LEFT", epPlayer, "RIGHT", 6, 0)
	gpPlayer:SetScript("OnClick", function()
		toPlayer("gp")
	end)
	local epRaid = button(c, "EP to raid", 105)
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

function Window:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")
	local st = ST:CreateST(COLS, ROWS, 16, nil, holder)
	st.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -50)
	self.controls = self:CreateControls(holder, st)
	self.holder, self.st = holder, st
	return holder
end

function Window:Show()
	if self.frame then
		self:Refresh()
		return
	end
	local isOfficer = ns.IsOfficer()
	local frame = AceGUI:Create("Frame")
	frame:SetTitle("SoT EPGP")
	frame:SetLayout("Flow")
	frame:SetWidth(500)
	frame:SetHeight(ROWS * 16 + 130 + (isOfficer and CONTROLS_HEIGHT or 0))
	frame:SetCallback("OnClose", function(widget)
		Window.holder:Hide()
		Window.holder:SetParent(nil)
		Window.holder:ClearAllPoints()
		AceGUI:Release(widget)
		Window.frame = nil
	end)

	local options = self:Options()
	local function checkBox(label, key)
		local box = AceGUI:Create("CheckBox")
		box:SetLabel(label)
		box:SetValue(options[key])
		box:SetCallback("OnValueChanged", function(_, _, value)
			options[key] = value
			Window:Refresh()
		end)
		frame:AddChild(box)
	end
	checkBox("Only max level", "maxOnly")
	checkBox("Only the raid", "raidOnly")

	local holder = self:Holder()
	holder:SetParent(frame.content)
	holder:SetAllPoints(frame.content)
	holder:Show()
	self.controls:SetShown(isOfficer)

	self.frame = frame
	self:Refresh()
end

function Window:Toggle()
	if self.frame then
		self.frame:Hide()
	else
		self:Show()
	end
end

ns.OnChange(function()
	Window:Refresh()
end)

-- New members and leavers show without waiting for a ledger change.
local roster = CreateFrame("Frame")
roster:RegisterEvent("GUILD_ROSTER_UPDATE")
roster:SetScript("OnEvent", function()
	Window:Refresh()
end)
