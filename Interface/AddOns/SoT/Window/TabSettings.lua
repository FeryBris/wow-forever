-- Settings a member may want: checkboxes, what each does below it. The raid
-- recording's are in the council window (SoT_EPGP\TabSettings.lua).

local _, SoT = ...
local Window = SoT.window

local Settings = { title = "Settings" }
Window.tabs.settings = Settings

local ROW = 52

local OPTIONS = {
	{
		label = "Minimap icon",
		hint = function()
			return "A click opens this window" .. (SoT.OpenWindow and "" or ", a right-click the settings")
				.. ". Drag it around the minimap. If you hid it, /sot minimap brings it back."
		end,
		get = function()
			return SoT.minimap:Shown()
		end,
		set = function(on)
			SoT.minimap:SetShown(on)
		end,
	},
	{
		label = "BiS lists on item tooltips",
		hint = function()
			return "Every item's tooltip says whether it's on your BiS list, and for which specs it's BiS."
		end,
		get = function()
			return SoT.bis:Enabled()
		end,
		set = function(on)
			SoTDB.bisTooltip = on
		end,
	},
}

-- SoT_Guild before 1.1.1 adds its own here; now it's in the council window.
Settings.options = OPTIONS

function Settings:Create(panel)
	self.checks = {}
	for i, option in ipairs(OPTIONS) do
		local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
		check:SetSize(26, 26)
		check:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
		check:SetScript("OnClick", function(self)
			option.set(self:GetChecked() and true or false)
		end)
		local label = Window.Text(panel, "GameFontNormal")
		label:SetPoint("TOPLEFT", 32, -(i - 1) * ROW - 6)
		label:SetText(option.label)
		local hint = Window.Text(panel, "GameFontHighlightSmall")
		hint:SetPoint("TOPLEFT", 32, -(i - 1) * ROW - 25)
		hint:SetText(option.hint())
		self.checks[i] = check
	end
	local version = Window.Text(panel, "GameFontDisableSmall")
	version:SetPoint("BOTTOMLEFT", 0, 4)
	version:SetText("SoT " .. SoT.VERSION)
end

function Settings:Refresh()
	for i, option in ipairs(OPTIONS) do
		self.checks[i]:SetChecked(option.get())
	end
end
