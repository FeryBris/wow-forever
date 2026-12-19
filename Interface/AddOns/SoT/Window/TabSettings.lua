-- Settings a member may want, as checkboxes. With SoT_EPGP also a button to the
-- raid recording's own (lowest quality, bench groups; its Raid\Options.lua).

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
}

-- SoT_Guild adds its own (before the window is first opened).
Settings.options = OPTIONS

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
	if SoT.commands.config then -- the council's, from SoT_EPGP
		Window.Button(panel, 200, "Raid recording settings", function()
			SoT.commands.config()
		end):SetPoint("TOPLEFT", 0, -#OPTIONS * 48 - 8)
	end
	local version = Window.Text(panel, "GameFontDisableSmall")
	version:SetPoint("BOTTOMLEFT", 0, 4)
	version:SetText("SoT " .. SoT.VERSION .. ". Commands: /sot help")
end

function Settings:Refresh()
	for i, option in ipairs(OPTIONS) do
		self.checks[i]:SetChecked(option.get())
	end
end
