-- Settings tab: the raid recording's (this account's own; Raid\Options.lua has
-- the values) and a button to EPGP's, which the officers share (Options.lua).
-- SoT_Guild's checkbox comes in SoT.councilOptions, when that addon is there.
-- What a setting does is below it. The language is SoT's own setting.

local _, ns = ...
local L = _G.SoT.L

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.settings = Tab

local function text(parent, font, x, y, value)
	local line = parent:CreateFontString(nil, "OVERLAY", font)
	line:SetPoint("TOPLEFT", x, y)
	line:SetJustifyH("LEFT")
	line:SetText(value)
	return line
end

-- What a setting does, below it; wraps at the tab's edge.
local function hint(parent, x, y, value)
	local line = text(parent, "GameFontHighlightSmall", x, y, value)
	line:SetPoint("TOPRIGHT", -4, y)
	line:SetWordWrap(true)
end

-- Raid\Options.lua's quality and bench, with their get and set.
local function raid()
	return _G.SoT.raid.Options:Table().args
end

function Tab:Holder()
	if self.holder then
		return self.holder
	end
	local holder = CreateFrame("Frame")
	self.holder = holder

	text(holder, "GameFontNormalLarge", 4, -8, L("Raid recording"))
	hint(holder, 4, -30, L("Only for you: these are not sent to the other officers."))

	text(holder, "GameFontNormal", 4, -54, L("Lowest item quality recorded"))
	self.quality = ns.Button(holder, "", 140)
	self.quality:SetPoint("TOPLEFT", 2, -72)
	hint(holder, 4, -100, L("Loot below this quality is not recorded."))
	self.quality:SetScript("OnClick", function(button)
		ns.Menu(button, function(root)
			local option = raid().quality
			for quality = 2, 5 do
				root:CreateButton(option.values[quality], function()
					option.set(nil, quality)
					Tab:Refresh()
				end)
			end
		end)
	end)

	text(holder, "GameFontNormal", 4, -128, L("Raid groups that are the bench"))
	self.bench = {}
	for group = 1, 8 do
		local check = ns.CheckBox(holder, tostring(group), false, function(on)
			raid().bench.set(nil, group, on)
		end)
		check:SetPoint("TOPLEFT", 2 + (group - 1) * 52, -144)
		self.bench[group] = check
	end
	hint(holder, 4, -174, L("Everyone in these groups is on the bench: they get its share of a boss's EP."))

	text(holder, "GameFontNormalLarge", 4, -212, "EPGP")
	hint(holder, 4, -264, L("Base GP, minimum EP, decay, EP per boss, the bench's share, prices of single items, and where changes are announced. ")
		.. L("Only officers can change them; the values go to every officer, the announcements are your own."))
	local epgp = ns.Button(holder, L("EPGP settings"), 140)
	epgp:SetPoint("TOPLEFT", 2, -236)
	epgp:SetScript("OnClick", function()
		ns.Options:Open()
	end)

	self.others = {}
	local others = _G.SoT.councilOptions or {}
	if #others > 0 then
		text(holder, "GameFontNormalLarge", 4, -312, L("Guild"))
	end
	for i, option in ipairs(others) do
		local y = -336 - (i - 1) * 60
		local check = ns.CheckBox(holder, L(option.label), option.get(), option.set)
		check:SetPoint("TOPLEFT", 2, y)
		if option.hint then
			hint(holder, 30, y - 26, L(option.hint))
		end
		self.others[i] = { check = check, option = option }
	end
	local y = -(#others > 0 and 336 + #others * 60 or 312)
	text(holder, "GameFontNormalLarge", 4, y, L("Language"))
	_G.SoT.window.Language(holder, 2, y - 24)
	hint(holder, 4, y - 56, L("Of both SoT windows. Changes after a reload of the interface."))
	return holder
end

function Tab:Refresh()
	local options = raid()
	self.quality:SetText(options.quality.values[options.quality.get()] or "Epic")
	for group, check in ipairs(self.bench) do
		check:SetChecked(options.bench.get(nil, group))
	end
	for _, other in ipairs(self.others) do
		other.check:SetChecked(other.option.get())
	end
end
