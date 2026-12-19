-- Settings a member may want: checkboxes, what each does below it. The raid
-- recording's are in the council window (SoT_EPGP\TabSettings.lua).

local _, SoT = ...
local L = SoT.L
local Window = SoT.window

local Settings = { title = "Settings" }
Window.tabs.settings = Settings

local ROW = 52

local OPTIONS = {
	{
		label = "Minimap icon",
		hint = function()
			return L("A click opens this window") .. (SoT.OpenWindow and "" or L(", a right-click the settings"))
				.. L(". Drag it around the minimap. If you hid it, /sot minimap brings it back.")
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
			return L("Every item's tooltip says whether it's on your BiS list, and for which specs it's BiS.")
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

-- The language's dropdown, and a button to reload once another one is picked;
-- the council window's Settings tab has it too.
function Window.Language(parent, x, y)
	local pick, reload
	local function refresh()
		local key = SoTDB.language or "en"
		pick:OverrideText(key == "cs" and L("Czech") or "English")
		reload:SetShown(key ~= SoT.language)
	end
	pick = Window.Dropdown(parent, 130, function(root)
		for _, l in ipairs({ { "en", "English" }, { "cs", "Czech" } }) do
			root:CreateRadio(L(l[2]), function()
				return (SoTDB.language or "en") == l[1]
			end, function()
				SoTDB.language = l[1]
				refresh()
			end)
		end
	end)
	pick:SetPoint("TOPLEFT", x, y)
	reload = Window.Button(parent, 110, L("Reload"), ReloadUI)
	reload:SetPoint("LEFT", pick, "RIGHT", 8, 0)
	refresh()
end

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
		label:SetText(L(option.label))
		local hint = Window.Text(panel, "GameFontHighlightSmall")
		hint:SetPoint("TOPLEFT", 32, -(i - 1) * ROW - 25)
		hint:SetText(option.hint())
		self.checks[i] = check
	end
	local y = -#OPTIONS * ROW
	Window.Heading(panel, L("Language"), 4, y - 6)
	Window.Language(panel, 2, y - 24)
	local hint = Window.Text(panel, "GameFontHighlightSmall")
	hint:SetPoint("TOPLEFT", 4, y - 56)
	hint:SetText(L("Of both SoT windows. Changes after a reload of the interface."))
	local version = Window.Text(panel, "GameFontDisableSmall")
	version:SetPoint("BOTTOMLEFT", 0, 4)
	version:SetText("SoT " .. SoT.VERSION)
end

function Settings:Refresh()
	for i, option in ipairs(OPTIONS) do
		self.checks[i]:SetChecked(option.get())
	end
end
