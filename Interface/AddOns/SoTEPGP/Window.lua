-- /sotepgp show: standings (Name, EP, GP, PR), optionally only the raid.
-- AceGUI-3.0 and lib-st (ScrollingTable) come with RCLootCouncil.

local _, ns = ...

local AceGUI = LibStub("AceGUI-3.0")
local ST = LibStub("ScrollingTable")

local Window = {}
ns.Window = Window

local ROWS = 20

local COLS = {
	{ name = "Name", width = 150, defaultsort = "asc" },
	{ name = "EP", width = 60, align = "RIGHT" },
	{ name = "GP", width = 60, align = "RIGHT" },
	{ name = "PR", width = 60, align = "RIGHT", sort = "dsc" },
}

function Window:Data()
	local inRaid
	if self.raidOnly and IsInRaid() then
		local _, seen = ns.LootCouncil:RaidMembers()
		inRaid = seen
	end
	local rows = {}
	for name, s in pairs(ns.Ledger:Standings()) do
		if not inRaid or inRaid[name] then
			rows[#rows + 1] = { name, s.ep, s.gp, tonumber(string.format("%.2f", s.pr)) }
		end
	end
	return rows
end

function Window:Refresh()
	if self.st and self.frame then
		self.st:SetData(self:Data(), true)
		local settings = ns.Settings()
		self.frame:SetStatusText(string.format("PR = EP / (GP + %d)   min EP %d   decay %d %%   boss EP %d   bench %d %%",
			settings.baseGP, settings.minEP, settings.decayPct, settings.bossEP, settings.benchPct))
	end
end

function Window:Show()
	if self.frame then
		self:Refresh()
		return
	end
	local frame = AceGUI:Create("Frame")
	frame:SetTitle("SoT EPGP")
	frame:SetLayout("Flow")
	frame:SetWidth(400)
	frame:SetHeight(ROWS * 16 + 130)
	frame:SetCallback("OnClose", function(widget)
		AceGUI:Release(widget)
		Window.frame, Window.st = nil, nil
	end)

	local raidOnly = AceGUI:Create("CheckBox")
	raidOnly:SetLabel("Only the raid")
	raidOnly:SetValue(self.raidOnly or false)
	raidOnly:SetCallback("OnValueChanged", function(_, _, value)
		Window.raidOnly = value
		Window:Refresh()
	end)
	frame:AddChild(raidOnly)

	local st = ST:CreateST(COLS, ROWS, 16, nil, frame.content)
	st.frame:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 0, -50)

	self.frame, self.st = frame, st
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
