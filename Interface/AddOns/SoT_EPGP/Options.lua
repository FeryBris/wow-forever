-- Settings (AceConfig-3.0, from RCLootCouncil): under RCLootCouncil in the
-- game's options, or from the council window's Settings tab. Officers change them; each change is
-- versioned (settings.t) and sent to the guild. officerRank: guild master only.

local _, ns = ...
local SoT = _G.SoT

local L = SoT.L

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
		name = L("GP per response"),
		inline = true,
		order = 20,
		args = {
			info = {
				type = "description",
				order = 0,
				name = L("How much of an item's GP each RCLootCouncil button pays, in %. An item on the winner's guild BiS list pays at least button 1's %, whichever button was clicked. Award reasons (Disenchant, Banking...) pay nothing."),
			},
		},
	}
	for i = 1, RESPONSE_BUTTONS do
		responses.args["r" .. i] = {
			type = "range",
			name = L("Button ") .. i,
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

	local general = {
		type = "group",
		name = L("General"),
		order = 1,
		args = {
			info = {
				type = "description",
				order = 0,
				name = L("Officers change these; the change goes to every officer. PR = EP / (GP + base GP)."),
			},
			baseGP = number("baseGP", L("Base GP"), L("Added to GP in PR, so a new player isn't on top."), 1, 0, 1000),
			minEP = number("minEP", L("Minimum EP"), L("Below this a player has no PR."), 2, 0, 1000),
			decayPct = number("decayPct", L("Decay %"), L("What /sot epgp decay takes from everyone's EP and GP."), 3, 0, 50),
			bossEP = number("bossEP", L("EP per boss"), L("Unless the boss has its own value (/sot epgp bossep)."), 4, 0, 1000),
			benchPct = number("benchPct", L("Bench EP %"), L("Of the boss EP, for the bench (Raids tab)."), 5, 0, 100, 5),
			gpBase = number("gpBase", L("GP base"), L("GP = base x 2^(item level / 26 + quality - 4) x slot."), 6, 0.5, 50, 0.01),
			autoBossEP = toggle("autoBossEP", L("EP for boss kills automatically"), L("Given by the master looter or raid leader, if an officer, while RCLootCouncil handles the loot."), 10),
			autoGP = toggle("autoGP", L("GP when RCLootCouncil awards an item"), L("Charged by the master looter, if an officer."), 11),
			responses = responses,
			officerRank = {
				type = "select",
				name = L("Officers"),
				desc = L("Guild ranks up to this one may award EP / GP and change settings. Guild master only."),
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

	return {
		type = "group",
		name = "SoT EPGP",
		childGroups = "tab",
		disabled = function()
			return not ns.IsOfficer()
		end,
		args = {
			general = general,
			prices = Options:PriceGroup(),
			announce = Options:AnnounceGroup(),
		},
	}
end

-- Announcements tab: this account's own choice (Announce.lua), not synced.
function Options:AnnounceGroup()
	local function channel(kind, name, desc, order)
		return {
			type = "select",
			name = name,
			desc = desc,
			order = order,
			width = "double",
			values = ns.ANNOUNCE_CHANNELS,
			get = function()
				return ns.AnnounceChannel(kind)
			end,
			set = function(_, value)
				ns.db.prefs["announce_" .. kind] = value
			end,
		}
	end
	return {
		type = "group",
		name = L("Announcements"),
		order = 3,
		args = {
			info = {
				type = "description",
				order = 0,
				name = L("Where what you do is announced. Your own choice, not sent to other officers; it's always printed in your chat window too."),
			},
			loot = channel("loot", L("Loot awarded"), L("GP for an item RCLootCouncil awarded, or one awarded by hand."), 1),
			action = channel("action", L("Other actions"),
				L("EP for boss kills, EP / GP given by hand, changes to awards, decay."), 2),
			undo = channel("undo", L("Undo and removals"), L("Undone rows and removed awards."), 3),
			raid = channel("raid", L("Raid events"),
				L("SoTRaid: recording started, raid finished, boss killed. Announced by the raid leader (or whoever started / ended it by hand)."), 4),
		},
	}
end

-- Item prices tab --------------------------------------------------------

local newItemID, newPrice

-- "Name (item level)" once the client has the item, else "Item 12345" and
-- a request to load it (GET_ITEM_INFO_RECEIVED refreshes the tab).
local function itemLabel(itemID)
	local name, link, _, itemLevel = C_Item.GetItemInfo(itemID)
	if not name then
		if C_Item.RequestLoadItemDataByID then
			C_Item.RequestLoadItemDataByID(itemID)
		end
		return "Item " .. itemID, "Item " .. itemID
	end
	return string.format("%s (%d)", link or name, itemLevel or 0), name
end

local function formulaText(itemID)
	if not C_Item.GetItemInfo(itemID) then
		return L("loading item...")
	end
	local gp = ns.Pricing:FormulaGP(itemID)
	return gp and L("formula ") .. gp .. " GP" or L("no formula price (no slot)")
end

function Options:PriceGroup()
	local group = {
		type = "group",
		name = L("Item prices"),
		order = 2,
		args = {
			info = {
				type = "description",
				order = 0,
				name = L("Items with a price of their own instead of the formula (tokens, quest items, anything it gets wrong). 0 = free. Paste an item with shift-click, or type its ID."),
			},
			newItem = {
				type = "input",
				name = L("Item"),
				order = 1,
				width = 1.6,
				get = function()
					return newItemID and select(2, C_Item.GetItemInfo(newItemID)) or (newItemID and tostring(newItemID)) or ""
				end,
				set = function(_, value)
					newItemID = ns.ItemIdFromLink(value) or tonumber(value)
					if newItemID and not newPrice then
						newPrice = ns.Pricing:FormulaGP(newItemID)
					end
				end,
			},
			newPrice = {
				type = "input",
				name = "GP",
				order = 2,
				width = 0.5,
				get = function()
					return newPrice and tostring(newPrice) or ""
				end,
				set = function(_, value)
					newPrice = tonumber(value)
				end,
			},
			add = {
				type = "execute",
				name = L("Add"),
				order = 3,
				width = 0.5,
				disabled = function()
					return not ns.IsOfficer() or not newItemID or not newPrice or newPrice < 0
				end,
				func = function()
					ns.Pricing:SetItemGP(newItemID, math.floor(newPrice))
					newItemID, newPrice = nil, nil
				end,
			},
			newFormula = {
				type = "description",
				order = 4,
				name = function()
					return newItemID and (itemLabel(newItemID) .. ": " .. formulaText(newItemID)) or ""
				end,
				hidden = function()
					return not newItemID
				end,
			},
			list = {
				type = "header",
				name = L("Priced items"),
				order = 10,
			},
		},
	}

	local ids = {}
	for key, entry in pairs(ns.db.itemValues) do
		if not entry.removed then
			ids[#ids + 1] = tonumber(key)
		end
	end
	table.sort(ids, function(a, b)
		local _, nameA = itemLabel(a)
		local _, nameB = itemLabel(b)
		return nameA < nameB
	end)

	if #ids == 0 then
		group.args.none = { type = "description", order = 11, name = L("No item has its own price yet.") }
	end

	for i, itemID in ipairs(ids) do
		local key = tostring(itemID)
		group.args["item" .. key] = {
			type = "description",
			order = 10 + i * 3,
			width = 1.6,
			fontSize = "medium",
			name = function()
				local entry = ns.db.itemValues[key]
				return itemLabel(itemID) .. "\n|cff888888" .. formulaText(itemID)
					.. (entry and entry.by and (L(", set by ") .. entry.by) or "") .. "|r"
			end,
		}
		group.args["price" .. key] = {
			type = "input",
			name = "GP",
			order = 10 + i * 3 + 1,
			width = 0.5,
			get = function()
				local entry = ns.db.itemValues[key]
				return entry and tostring(entry.value) or ""
			end,
			set = function(_, value)
				local gp = tonumber(value)
				if gp and gp >= 0 then
					ns.Pricing:SetItemGP(itemID, math.floor(gp))
				end
			end,
		}
		group.args["remove" .. key] = {
			type = "execute",
			name = L("Remove"),
			order = 10 + i * 3 + 2,
			width = 0.5,
			confirm = true,
			confirmText = L("Use the formula again for this item?"),
			func = function()
				ns.Pricing:ClearItemGP(itemID)
			end,
		}
	end

	return group
end

-- The tab follows prices other officers send, and item names as they load.
local refresher = CreateFrame("Frame")
refresher:RegisterEvent("GET_ITEM_INFO_RECEIVED")
refresher:SetScript("OnEvent", function()
	LibStub("AceConfigRegistry-3.0"):NotifyChange("SoTEPGP")
end)
ns.OnChange(function()
	LibStub("AceConfigRegistry-3.0"):NotifyChange("SoTEPGP")
end)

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

-- Czech letters (SoT.Fonts) in AceConfig's dialog, the council's window and the
-- game's options alike. Its widgets are shared by every addon: they get their
-- own fonts back before a redraw uses them again, and when the page closes.
-- Not reached: an open dropdown's entries and the question before Remove -
-- their Czech keeps to letters the game's font has.
local APPS = { SoTEPGP = true, SoT = true } -- SoT: Raid\Options.lua
local undo, hooked, depth = {}, {}, 0

-- A text's height, measured again in our font.
local function measure(widget)
	if widget.type == "Label" and widget.label and widget.SetText then
		widget:SetText(widget.label:GetText())
	end
	for _, child in ipairs(widget.children or {}) do
		measure(child)
	end
end

local function czechFonts(root)
	if not (root and root.frame) then
		return
	end
	if not hooked[root.frame] then
		hooked[root.frame] = true
		root.frame:HookScript("OnHide", function()
			SoT.FontsBack(undo)
		end)
	end
	ns.CloseText(root.frame, undo)
	SoT.Fonts(root.frame, undo)
	measure(root)
	if root.DoLayout then
		root:DoLayout()
	end
end

local function czechDialog()
	local dialog = LibStub("AceConfigDialog-3.0")
	if SoT.language ~= "cs" or not dialog.FeedGroup then
		return
	end
	local feed = dialog.FeedGroup
	dialog.FeedGroup = function(self, app, options, container, root, ...)
		if not APPS[app] then
			return feed(self, app, options, container, root, ...)
		end
		if depth == 0 then
			SoT.FontsBack(undo)
		end
		depth = depth + 1
		local ok, err = pcall(feed, self, app, options, container, root, ...)
		depth = depth - 1
		if not ok then
			error(err, 0)
		end
		if depth == 0 then
			czechFonts(root)
		end
	end
	local tooltip, busy = dialog.tooltip, false
	if tooltip then
		hooksecurefunc(tooltip, "Show", function()
			local owner = not busy and tooltip:GetOwner()
			local widget = owner and owner.obj
			if widget and widget.GetUserData and APPS[widget:GetUserData("appName") or ""] then
				busy = true
				SoT.TipFonts(tooltip)
				tooltip:Show() -- its size again
				busy = false
			end
		end)
	end
end

function Options:Init()
	czechDialog()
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
	local dialog = LibStub("AceConfigDialog-3.0")
	dialog:Open("SoTEPGP")
	local window = dialog.OpenFrames["SoTEPGP"]
	if window then
		ns.Darken(window.frame)
	end
end
