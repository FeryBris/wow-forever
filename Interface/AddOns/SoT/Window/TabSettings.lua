-- Settings a member may want, as checkboxes; the raid recording's own (lowest
-- quality, bench groups) stay in the game's options (Raid\Options.lua).

local _, SoT = ...
local Window = SoT.window

local Settings = { title = "Settings" }
Window.tabs.settings = Settings

local OPTIONS = {
	{
		label = "Minimap icon",
		hint = "Opens this window. Drag it around the minimap; /sot minimap brings it back.",
		get = function()
			return SoT.minimap:Shown()
		end,
		set = function(on)
			SoT.minimap:SetShown(on)
		end,
	},
	{
		label = "BiS lists on item tooltips",
		hint = "Whether an item is on your list, and for which specs it's BiS.",
		get = function()
			return SoT.bis:Enabled()
		end,
		set = function(on)
			SoTDB.bisTooltip = on
		end,
	},
	{
		label = "Read the gear of guild members near you",
		hint = "For the website, so it also knows the gear of members without this addon. Never in combat.",
		get = function()
			return not (SoTDB.chars and SoTDB.chars.inspectOff)
		end,
		set = function(on)
			SoTDB.chars = SoTDB.chars or {}
			SoTDB.chars.inspectOff = not on
		end,
	},
	{
		label = "Combat log on in raids and dungeons",
		hint = "SoT Companion reads the fights from it for the website. The addon never turns it off.",
		get = function()
			return not (SoTDB.raid and SoTDB.raid.settings and SoTDB.raid.settings.autoLog == false)
		end,
		set = function(on)
			SoTDB.raid = SoTDB.raid or {}
			SoTDB.raid.settings = SoTDB.raid.settings or {}
			SoTDB.raid.settings.autoLog = on
		end,
	},
}

function Settings:Create(panel)
	self.checks = {}
	for i, option in ipairs(OPTIONS) do
		local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
		check:SetSize(26, 26)
		check:SetPoint("TOPLEFT", 0, -(i - 1) * 48)
		check:SetScript("OnClick", function(self)
			option.set(self:GetChecked() and true or false)
		end)
		local label = Window.Text(panel, "GameFontNormal")
		label:SetPoint("TOPLEFT", 32, -(i - 1) * 48 - 5)
		label:SetText(option.label)
		local hint = Window.Text(panel, "GameFontDisableSmall")
		hint:SetPoint("TOPLEFT", 32, -(i - 1) * 48 - 22)
		hint:SetText(option.hint)
		self.checks[i] = check
	end
	Window.Button(panel, 200, "Raid recording settings", function()
		SoT.commands.config()
	end):SetPoint("TOPLEFT", 0, -#OPTIONS * 48 - 8)
	local version = Window.Text(panel, "GameFontDisableSmall")
	version:SetPoint("BOTTOMLEFT", 0, 4)
	version:SetText("SoT " .. SoT.VERSION .. ". Commands: /sot help")
end

function Settings:Refresh()
	for i, option in ipairs(OPTIONS) do
		self.checks[i]:SetChecked(option.get())
	end
end
