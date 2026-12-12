-- Who wants the item: the website's wishlists and the pre-raid BiS lists.
--
-- - Wishlist: SoT_WebData.wishlist[itemID] (SoT's WebData.lua, written by
--   SoT Companion; council members only get it, and only while wishlists
--   are on on the website).
-- - BiS: WoW Forever BiS (WoWForeverBiS, optional) keeps its lists in the
--   global WFBIS_DATA (one packed string per spec, read here the same way
--   it reads them). Forever BiS Lists keeps its data in its own addon
--   namespace - nothing another addon can read.
--
-- Shown as a "Wants" button left of GP in RCLootCouncil's voting frame
-- (hover: the names; BiS for the raid's members of that class), and a line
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

-- { wish = {names}, bis = { { spec, pos, slot, class, names } } }
function Wants:For(itemID)
	local result = { wish = self:Wishlist(itemID), bis = {} }
	local entries = self:BisIndex()[itemID]
	if entries then
		local members = raidByClass()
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
	if #wants.wish > 0 then
		lines[#lines + 1] = { "SoT wishlist: " .. table.concat(wants.wish, ", "), 1, 0.82, 0 }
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
			GameTooltip:AddLine("Nobody's wishlist, on no pre-raid BiS list.", 0.55, 0.55, 0.55, true)
		end
		if not WFBIS_DATA then
			GameTooltip:AddLine("BiS lists: install WoW Forever BiS.", 0.55, 0.55, 0.55, true)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	self.button = b
	return b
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
	local wants = self:For(itemID)
	local inRaid = 0
	for _, entry in ipairs(wants.bis) do
		inRaid = inRaid + #entry.names
	end
	b:SetText(string.format("Wants %d/%d", #wants.wish, inRaid))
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

-- Item tooltips: the wishlist only (the BiS addons add their own lines).
function Wants:AddTooltipLines(tooltip, data)
	local id = data and data.id
	if not tooltip or not tooltip.AddLine or ns.IsSecret(id) or type(id) ~= "number" then
		return
	end
	local wish = self:Wishlist(id)
	if #wish > 0 then
		tooltip:AddLine("SoT wishlist: " .. table.concat(wish, ", "), 1, 0.82, 0, true)
	end
end
