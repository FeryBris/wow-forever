-- SoTRaid's settings in the game's options (AddOns > SoT Raid) and
-- /sotraid config. Personal settings, unlike SoTEPGP's officer ones: they
-- stay in this account's SoTDB.raid.settings and aren't sent to anyone.
-- AceConfig-3.0 comes with RCLootCouncil (an optional dependency, loaded
-- first); without it the settings are only the /sotraid commands.

local _, SoT = ...
local ns = SoT.raid

local Options = {}
ns.Options = Options

local QUALITY = { [2] = "Uncommon", [3] = "Rare", [4] = "Epic", [5] = "Legendary" }

local function settings()
	return SoTDB.raid and SoTDB.raid.settings or {}
end

local function benchGroup(group)
	for _, g in ipairs(settings().benchGroups or {}) do
		if g == group then
			return true
		end
	end
	return false
end

local function setBenchGroup(group, on)
	local list = {}
	for g = 1, 8 do
		if (g == group and on) or (g ~= group and benchGroup(g)) then
			list[#list + 1] = g
		end
	end
	settings().benchGroups = list
	if ns.Tracker and ns.Tracker:Current() then
		ns.Tracker:Snapshot()
	end
end

function Options:Table()
	return {
		type = "group",
		name = "SoT Raid",
		args = {
			intro = {
				type = "description",
				order = 1,
				name = "Records guild raids for the SoT website: who was there, every pull, loot. Dungeon runs and pug raids are left to SoT Companion. /sotraid",
			},
			autoLog = {
				type = "toggle",
				order = 10,
				width = "full",
				name = "Combat log on in raids and dungeons",
				desc = "Turns the combat log (advanced) on when you enter a raid or dungeon, so SoT Companion can record "
					.. "every fight for the website. It's never turned off by this.",
				get = function()
					return settings().autoLog ~= false
				end,
				set = function(_, value)
					settings().autoLog = value
				end,
			},
			quality = {
				type = "select",
				order = 20,
				name = "Lowest item quality recorded",
				values = QUALITY,
				get = function()
					return settings().minQuality or 4
				end,
				set = function(_, value)
					settings().minQuality = value
				end,
			},
			bench = {
				type = "multiselect",
				order = 30,
				name = "Raid groups that are the bench",
				desc = "Everyone in these groups is on the bench by themselves.",
				values = { "1", "2", "3", "4", "5", "6", "7", "8" },
				get = function(_, group)
					return benchGroup(group)
				end,
				set = function(_, group, on)
					setBenchGroup(group, on)
				end,
			},
		},
	}
end

local function libs()
	if not LibStub then
		return nil
	end
	return LibStub("AceConfig-3.0", true), LibStub("AceConfigDialog-3.0", true)
end

function Options:Init()
	local config, dialog = libs()
	if not config or not dialog then
		return
	end
	config:RegisterOptionsTable("SoT", function()
		return Options:Table()
	end)
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_LOGIN")
	frame:SetScript("OnEvent", function()
		frame:UnregisterEvent("PLAYER_LOGIN")
		pcall(dialog.AddToBlizOptions, dialog, "SoT", "SoT")
	end)
	self.ready = true
end

-- False if AceConfig (embedded in SoT\Libs) didn't load: the caller says so.
function Options:Open()
	local _, dialog = libs()
	if not self.ready or not dialog then
		return false
	end
	dialog:Open("SoT")
	return true
end

Options:Init()
