-- Who wants the item: the guild's BiS lists, the website's wishlists and the
-- pre-raid BiS lists.
--
-- - Needs: SoT_WebData.bisNeeds[itemID] = { { name, class, spec } } - raiders
--   with the item (or the piece a token buys) on their BiS list who don't
--   have it yet. Council members only get it. Shown by PR, ours (the ledger).
-- - Off-spec: SoT_WebData.bisOff[itemID], as bisNeeds - raiders who need it
--   for their off-spec's list only. Not in the button's count.
-- - Own list: SoT_WebData.bisOwn[itemID] = { { name, class } } - raiders who
--   put it on the list they made themselves, not on the guild's. A note: not
--   in the button's count.
-- - Wishlist: SoT_WebData.wishlist[itemID] (SoT's WebData.lua, written by
--   SoT Companion; council members only get it, and only while wishlists
--   are on on the website).
-- - BiS: WoW Forever BiS (WoWForeverBiS, optional) keeps its lists in the
--   global WFBIS_DATA (one packed string per spec, read here the same way
--   it reads them). Forever BiS Lists keeps its data in its own addon
--   namespace - nothing another addon can read. Only for items the guild's
--   own lists don't have.
--
-- Shown as a "Wants 3" button left of GP in RCLootCouncil's voting frame
-- (how many in the raid need or wished for it; hover: the names), and lines
-- on item tooltips (TooltipDataProcessor Item post call, data.id - the way
-- Forever BiS Lists and Guilded add theirs).

local _, ns = ...

local Wants = {}
ns.Wants = Wants

local function rc()
	return LibStub("AceAddon-3.0"):GetAddon("RCLootCouncil", true)
end

function Wants:Wishlist(itemID)
	local data = SoT_WebData
	local list = type(data) == "table" and type(data.wishlist) == "table" and data.wishlist[itemID]
	return type(list) == "table" and list or {}
end

-- "Off-spec: A (Fury), B", best PR first; nil when nobody needs it for that.
function Wants:OffLine(itemID)
	local names = {}
	for i, p in ipairs(self:Needs(itemID, "bisOff")) do
		names[i] = p.name .. (p.spec and " (" .. p.spec .. ")" or "")
	end
	return #names > 0 and "Off-spec: " .. table.concat(names, ", ") or nil
end

-- "On their own list: A, B", nil when nobody has it there.
function Wants:OwnLine(itemID)
	local data = SoT_WebData
	local list = type(data) == "table" and type(data.bisOwn) == "table" and data.bisOwn[itemID]
	local names = {}
	for _, p in ipairs(type(list) == "table" and list or {}) do
		names[#names + 1] = type(p.name) == "string" and p.name or nil
	end
	return #names > 0 and "On their own list: " .. table.concat(names, ", ") or nil
end

-- { { name, class = "WARRIOR", spec, pr } }, best PR first.
function Wants:Needs(itemID, key)
	local data = SoT_WebData
	local needs = type(data) == "table" and data[key or "bisNeeds"]
	local list = type(needs) == "table" and needs[itemID]
	local out = {}
	for _, p in ipairs(type(list) == "table" and list or {}) do
		if type(p.name) == "string" then
			out[#out + 1] = {
				name = p.name,
				class = type(p.class) == "string" and p.class:gsub("%s", ""):upper() or "",
				spec = p.spec,
				pr = ns.db and ns.Ledger:StandingOf(p.name).pr or 0,
			}
		end
	end
	table.sort(out, function(a, b)
		if a.pr ~= b.pr then
			return a.pr > b.pr
		end
		return a.name < b.name
	end)
	return out
end

-- Whether one of the guild's own lists has the item.
local function onGuildLists(itemID)
	local data = SoT_WebData
	return type(data) == "table" and type(data.bis) == "table" and data.bis[itemID] ~= nil
end

-- itemID -> { { class = "WARRIOR", spec = "Fury", pos = 1, slot = "Head" } }
local bisIndex

local function specSlots(spec)
	local slots = rawget(spec, "slots")
	if type(slots) == "table" then
		return slots
	end
	local packed = rawget(spec, "pack")
	if type(packed) ~= "string" then
		return nil
	end
	local f = loadstring("return " .. packed)
	local ok, unpacked = pcall(f or error)
	return ok and type(unpacked) == "table" and unpacked.slots or nil
end

function Wants:BisIndex()
	if bisIndex then
		return bisIndex
	end
	bisIndex = {}
	local data = WFBIS_DATA
	if type(data) ~= "table" or type(data.specs) ~= "table" then
		return bisIndex
	end
	for _, spec in ipairs(data.specs) do
		local slots = type(spec.class) == "string" and specSlots(spec)
		for _, slot in ipairs(slots or {}) do
			for pos, item in ipairs(slot.items or {}) do
				if type(item.id) == "number" then
					local list = bisIndex[item.id] or {}
					bisIndex[item.id] = list
					list[#list + 1] = { class = spec.class:upper(), spec = spec.name, pos = pos, slot = slot.slot }
				end
			end
		end
	end
	return bisIndex
end

-- Raid members by class: classFile -> { names }.
local function raidByClass()
	local out = {}
	if not IsInRaid() then
		return out
	end
	for i = 1, GetNumGroupMembers() or 0 do
		local name, _, _, _, _, classFile = GetRaidRosterInfo(i)
		if name and classFile and not ns.IsSecret(name, classFile) then
			out[classFile] = out[classFile] or {}
			table.insert(out[classFile], ns.CanonicalName(name))
		end
	end
	return out
end

-- { needs = {people}, wish = {names}, bis = { { spec, pos, slot, class, names } },
--   inRaid = { [name] = true } or nil outside a raid }
function Wants:For(itemID)
	local result = { needs = self:Needs(itemID), wish = self:Wishlist(itemID), bis = {} }
	local members = raidByClass()
	if next(members) then
		result.inRaid = {}
		for _, names in pairs(members) do
			for _, name in ipairs(names) do
				result.inRaid[name] = true
			end
		end
	end
	local entries = not onGuildLists(itemID) and self:BisIndex()[itemID]
	if entries then
		for _, e in ipairs(entries) do
			result.bis[#result.bis + 1] = { spec = e.spec, pos = e.pos, slot = e.slot, class = e.class, names = members[e.class] or {} }
		end
	end
	return result
end

local function color(classFile)
	local c = ns.ClassColor(classFile)
	return c and string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) or "|cffffffff"
end

-- Lines for a tooltip: { text, r, g, b }.
function Wants:Lines(itemID, withRaid)
	local wants = self:For(itemID)
	local lines = {}
	if #wants.needs > 0 then
		lines[1] = { "SoT BiS, still needed by:", 0.41, 0.8, 0.94 }
		for _, p in ipairs(wants.needs) do
			local away = withRaid and wants.inRaid and not wants.inRaid[p.name]
			lines[#lines + 1] = { string.format("%s%s|r%s  PR %.2f%s", away and "|cff888888" or color(p.class), p.name,
				p.spec and (" (" .. p.spec .. ")") or "", p.pr, away and "  not in the raid" or ""),
				away and 0.53 or 0.85, away and 0.53 or 0.85, away and 0.53 or 0.85 }
		end
	end
	if #wants.wish > 0 then
		lines[#lines + 1] = { "SoT wishlist: " .. table.concat(wants.wish, ", "), 1, 0.82, 0 }
	end
	for _, line in ipairs({ self:OffLine(itemID) or false, self:OwnLine(itemID) or false }) do
		if line then
			lines[#lines + 1] = { line, 0.6, 0.6, 0.6 }
		end
	end
	for _, b in ipairs(wants.bis) do
		local text = string.format("%sBiS %d|r %s %s (%s)", b.pos == 1 and "|cffffd100" or "|cffaaaaaa", b.pos,
			b.spec, b.class:lower():gsub("^%l", string.upper), b.slot)
		if withRaid then
			text = text .. (#b.names > 0 and (": " .. color(b.class) .. table.concat(b.names, ", ") .. "|r") or ": |cff888888nobody in the raid|r")
		end
		lines[#lines + 1] = { text, 0.85, 0.85, 0.85 }
	end
	return lines, wants
end

-- Voting frame ---------------------------------------------------------------

function Wants:CurrentItemID()
	return ns.ItemIdFromLink(ns.VotingPrice:CurrentItem())
end

function Wants:Button(frame)
	if self.button then
		return self.button
	end
	local addon = rc()
	local b = addon:CreateButton("Wants", frame.content)
	b:SetPoint("RIGHT", ns.VotingPrice:Button(frame), "LEFT", -10, 0)
	b:SetScript("OnEnter", function(button)
		local itemID = Wants:CurrentItemID()
		GameTooltip:SetOwner(button, "ANCHOR_TOP")
		GameTooltip:AddLine("Who wants it")
		local lines = itemID and Wants:Lines(itemID, true) or {}
		for _, line in ipairs(lines) do
			GameTooltip:AddLine(line[1], line[2], line[3], line[4], true)
		end
		if #lines == 0 then
			GameTooltip:AddLine("Nobody needs it: on no raider's BiS list or wishlist.", 0.55, 0.55, 0.55, true)
		end
		if type(SoT_WebData) ~= "table" or type(SoT_WebData.bisNeeds) ~= "table" then
			GameTooltip:AddLine("No BiS lists from the website yet: open SoT Companion, then /reload.", 0.55, 0.55, 0.55, true)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	self.button = b
	return b
end

-- How many people need it or wished for it - in a raid, of those in it.
function Wants:Count(itemID)
	local wants = self:For(itemID)
	local seen, n = {}, 0
	local function add(name)
		if not seen[name] and (not wants.inRaid or wants.inRaid[name]) then
			seen[name] = true
			n = n + 1
		end
	end
	for _, p in ipairs(wants.needs) do
		add(p.name)
	end
	for _, name in ipairs(wants.wish) do
		add(name)
	end
	return n
end

function Wants:Refresh()
	local module = rc() and rc():GetModule("RCVotingFrame", true)
	local frame = module and module.frame
	if not frame or not frame.disenchant then
		return
	end
	local b = self:Button(frame)
	local itemID = self:CurrentItemID()
	if not itemID then
		b:Hide()
		return
	end
	b:SetText("Wants " .. self:Count(itemID))
	b:Show()
end

-- The button refreshes with VotingPrice's (VotingPrice:Refresh).
function Wants:Init()
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip, data)
			pcall(Wants.AddTooltipLines, Wants, tooltip, data)
		end)
	end
end

local TOOLTIP_NAMES = 8

-- Item tooltips: who still needs it and the wishlist, one line each (which
-- specs it is BiS for is SoT's own line, Bis.lua).
function Wants:AddTooltipLines(tooltip, data)
	local id = data and data.id
	if not tooltip or not tooltip.AddLine or ns.IsSecret(id) or type(id) ~= "number" then
		return
	end
	local needs = self:Needs(id)
	if #needs > 0 then
		local names = {}
		for i = 1, math.min(#needs, TOOLTIP_NAMES) do
			names[i] = color(needs[i].class) .. needs[i].name .. "|r"
		end
		local more = #needs - #names
		tooltip:AddLine("Still need it: " .. table.concat(names, ", ") .. (more > 0 and (" +" .. more) or ""), 0.41, 0.8, 0.94, true)
	end
	local wish = self:Wishlist(id)
	if #wish > 0 then
		tooltip:AddLine("SoT wishlist: " .. table.concat(wish, ", "), 1, 0.82, 0, true)
	end
	for _, line in ipairs({ self:OffLine(id) or false, self:OwnLine(id) or false }) do
		if line then
			tooltip:AddLine(line, 0.6, 0.6, 0.6, true)
		end
	end
end
