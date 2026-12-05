-- Settings (AceConfig-3.0, from RCLootCouncil): under RCLootCouncil in the
-- game's options, or /sotepgp config. Officers change them; each change is
-- versioned (settings.t) and sent to the guild. officerRank: guild master only.

local _, ns = ...

local Options = {}
ns.Options = Options

local RESPONSE_BUTTONS = 6

local function changed()
	local settings = ns.Settings()
	settings.t = GetServerTime()
	ns.Sync:SendSettings()
	ns.Changed()
end

local function number(key, name, desc, order, min, max, step)
	return {
		type = "range",
		name = name,
		desc = desc,
		order = order,
		min = min,
		max = max,
		step = step or 1,
		get = function()
			return ns.Settings()[key]
		end,
		set = function(_, value)
			ns.Settings()[key] = value
			changed()
		end,
	}
end

local function toggle(key, name, desc, order)
	return {
		type = "toggle",
		name = name,
		desc = desc,
		order = order,
		width = "full",
		get = function()
			return ns.Settings()[key]
		end,
		set = function(_, value)
			ns.Settings()[key] = value
			changed()
		end,
	}
end

function Options:Table()
	local responses = {
		type = "group",
		name = "GP per response",
		inline = true,
		order = 20,
		args = {
			info = {
				type = "description",
				order = 0,
				name = "How much of an item's GP each RCLootCouncil button pays, in %. Award reasons (Disenchant, Banking...) pay nothing.",
			},
		},
	}
	for i = 1, RESPONSE_BUTTONS do
		responses.args["r" .. i] = {
			type = "range",
			name = "Button " .. i,
			order = i,
			min = 0,
			max = 200,
			step = 5,
			get = function()
				return ns.Settings().responses[tostring(i)] or 100
			end,
			set = function(_, value)
				ns.Settings().responses[tostring(i)] = value
				changed()
			end,
		}
	end

	return {
		type = "group",
		name = "SoT EPGP",
		disabled = function()
			return not ns.IsOfficer()
		end,
		args = {
			info = {
				type = "description",
				order = 0,
				name = "Officers change these; the change goes to every officer. PR = EP / (GP + base GP).",
			},
			baseGP = number("baseGP", "Base GP", "Added to GP in PR, so a new player isn't on top.", 1, 0, 1000),
			minEP = number("minEP", "Minimum EP", "Below this a player has no PR.", 2, 0, 1000),
			decayPct = number("decayPct", "Decay %", "What /sotepgp decay takes from everyone's EP and GP.", 3, 0, 50),
			bossEP = number("bossEP", "EP per boss", "Unless the boss has its own value (/sotepgp bossep).", 4, 0, 1000),
			benchPct = number("benchPct", "Bench EP %", "Of the boss EP, for the bench (/sotraid bench add).", 5, 0, 100, 5),
			gpBase = number("gpBase", "GP base", "GP = base x 2^(item level / 26 + quality - 4) x slot.", 6, 0.5, 50, 0.01),
			autoBossEP = toggle("autoBossEP", "EP for boss kills automatically", "Given by the master looter or raid leader, if an officer.", 10),
			autoGP = toggle("autoGP", "GP when RCLootCouncil awards an item", "Charged by the master looter, if an officer.", 11),
			responses = responses,
			officerRank = {
				type = "select",
				name = "Officers",
				desc = "Guild ranks up to this one may award EP / GP and change settings. Guild master only.",
				order = 30,
				values = function()
					local values = {}
					for i = 1, GuildControlGetNumRanks and GuildControlGetNumRanks() or 0 do
						values[i - 1] = GuildControlGetRankName(i)
					end
					return values
				end,
				disabled = function()
					return not ns.IsGuildMaster()
				end,
				get = function()
					return ns.Settings().officerRank
				end,
				set = function(_, value)
					ns.Settings().officerRank = value
					changed()
				end,
			},
		},
	}
end

-- RCLootCouncil adds its own options category in OnEnable (PLAYER_LOGIN),
-- after our ADDON_LOADED: wait for it, and stand alone if it never comes.
local function addToGameOptions(tries)
	local dialog = LibStub("AceConfigDialog-3.0")
	if pcall(dialog.AddToBlizOptions, dialog, "SoTEPGP", "SoT EPGP", "RCLootCouncil") then
		return
	end
	if tries < 10 then
		C_Timer.After(1, function()
			addToGameOptions(tries + 1)
		end)
	else
		dialog:AddToBlizOptions("SoTEPGP", "SoT EPGP")
	end
end

function Options:Init()
	LibStub("AceConfig-3.0"):RegisterOptionsTable("SoTEPGP", function()
		return Options:Table()
	end)
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_LOGIN")
	frame:SetScript("OnEvent", function()
		frame:UnregisterEvent("PLAYER_LOGIN")
		C_Timer.After(0, function()
			addToGameOptions(0)
		end)
	end)
end

function Options:Open()
	LibStub("AceConfigDialog-3.0"):Open("SoTEPGP")
end
