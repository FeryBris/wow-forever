-- Settings tab: the raid recording's (this account's own; Raid\Options.lua has
-- the values) and a button to EPGP's, which the officers share (Options.lua). SoT_Guild's checkbox comes in
-- SoT.councilOptions, when that addon is there.

local _, ns = ...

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

	text(holder, "GameFontNormalLarge", 4, -8, "Raid recording")
	text(holder, "GameFontDisableSmall", 4, -30,
		"Guild raids for the website: who was there, every pull, loot. Only for you, not sent to other officers. /sotraid")

	text(holder, "GameFontNormal", 4, -60, "Lowest item quality recorded")
	self.quality = ns.Button(holder, "", 140)
	self.quality:SetPoint("TOPLEFT", 2, -78)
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

	text(holder, "GameFontNormal", 4, -120, "Raid groups that are the bench")
	text(holder, "GameFontDisableSmall", 4, -136, "Everyone in these groups is on the bench by themselves.")
	self.bench = {}
	for group = 1, 8 do
		local check = ns.CheckBox(holder, tostring(group), false, function(on)
			raid().bench.set(nil, group, on)
		end)
		check:SetPoint("TOPLEFT", 2 + (group - 1) * 52, -152)
		self.bench[group] = check
	end

	text(holder, "GameFontNormalLarge", 4, -204, "EPGP")
	text(holder, "GameFontDisableSmall", 4, -226,
		"Base GP, decay, EP per boss, item prices, announcements. Officers change these; the change goes to every officer.")
	local epgp = ns.Button(holder, "EPGP settings", 140)
	epgp:SetPoint("TOPLEFT", 2, -246)
	epgp:SetScript("OnClick", function()
		ns.Options:Open()
	end)

	self.others = {}
	local others = _G.SoT.councilOptions or {}
	if #others > 0 then
		text(holder, "GameFontNormalLarge", 4, -292, "Guild")
	end
	for i, option in ipairs(others) do
		local y = -314 - (i - 1) * 44
		local check = ns.CheckBox(holder, option.label, option.get(), option.set)
		check:SetPoint("TOPLEFT", 2, y)
		text(holder, "GameFontDisableSmall", 30, y - 24, option.hint)
		self.others[i] = { check = check, option = option }
	end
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
