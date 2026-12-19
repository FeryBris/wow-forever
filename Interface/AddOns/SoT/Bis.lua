-- The guild's BiS lists on item tooltips. The data is the website's
-- (SoT_WebData, written into WebData.lua by SoT Companion):
--   bis[itemID]  = { { class = "Warrior", spec = "Fury 2H", slot = "Head",
--                  piece = "Crown..." }, ... } - a T1 token says which piece
--                  it buys
--   myBis[name]  = { spec = "Fury 2H", items = { [itemID] = "has" | "token"
--                  | "missing" } } - the player's own characters
--
-- First this character's own line, then the lists by class, its own class
-- first. /sot bis on | off. The lists: Window\TabBis.lua. Hooked as SoT_EPGP's Wants: TooltipDataProcessor
-- Item post call, data.id.

local _, SoT = ...

local Bis = {}
SoT.bis = Bis

local STATUS = {
	has = { "you have it", 0.12, 1, 0.12 },
	token = { "you won the token", 1, 0.6, 0.1 },
	missing = { "you need it", 1, 0.82, 0 },
}

local function webTable(key)
	local data = SoT_WebData
	local t = type(data) == "table" and data[key]
	return type(t) == "table" and t or nil
end

-- "Death Knight" / "DeathKnight" -> "DEATHKNIGHT"
local function classFile(name)
	return type(name) == "string" and name:gsub("%s", ""):upper() or nil
end

local function classColor(file)
	local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
	return c and string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) or "|cffffffff"
end

function Bis.PlayerClass()
	local _, file = UnitClass("player")
	return not SoT.raid.IsSecret(file) and file or nil
end

Bis.ClassFile = classFile

function Bis.ClassColor(name)
	return classColor(classFile(name))
end

function Bis:Enabled()
	return not (SoTDB and SoTDB.bisTooltip == false)
end

-- In the bags, the bank or worn now: newer than the website's answer.
local function owned(itemID)
	local count = C_Item and C_Item.GetItemCount or GetItemCount
	if not count then
		return false
	end
	local ok, n = pcall(count, itemID, true)
	return ok and not SoT.raid.IsSecret(n) and type(n) == "number" and n > 0
end

-- The list the website has this character on; nil: none.
local function myList()
	local mine = webTable("myBis")
	local name = mine and SoT.raid.UnitFullName("player")
	local list = name and mine[name]
	return type(list) == "table" and list or nil
end

function Bis:MySpec()
	local list = myList()
	return list and list.spec
end

-- The whole list this character is on ({ class, spec, items }); nil: none.
function Bis:MyList()
	local spec, class = self:MySpec(), Bis.PlayerClass()
	for _, list in ipairs(spec and webTable("bisLists") or {}) do
		if list.spec == spec and classFile(list.class) == class and type(list.items) == "table" then
			return list
		end
	end
	return nil
end

-- "has" | "token" | "missing" and the list's name; nil when the item isn't
-- on this character's list.
function Bis:Mine(itemID)
	local list = myList()
	local status = list and type(list.items) == "table" and list.items[itemID]
	if not STATUS[status] then
		return nil
	end
	if status == "missing" and owned(itemID) then
		status = "has"
	end
	return status, list.spec
end

-- { text, r, g, b } for each line; empty when no list has the item.
function Bis:Lines(itemID)
	local lists = webTable("bis")
	local entries = lists and lists[itemID]
	if type(entries) ~= "table" or #entries == 0 then
		return {}
	end
	local lines = {}
	local status, spec = self:Mine(itemID)
	if status then
		local s = STATUS[status]
		lines[1] = { string.format("SoT BiS (%s): %s", spec, s[1]), s[2], s[3], s[4] }
	else
		lines[1] = { "SoT BiS", 0.41, 0.8, 0.94 }
	end

	-- One line a class and piece: "Warrior: Fury, Arms - Crown of...".
	local groups, order = {}, {}
	for _, e in ipairs(entries) do
		local file = classFile(e.class)
		if file then
			local key = file .. "|" .. (e.piece or "")
			local g = groups[key]
			if not g then
				g = { file = file, class = e.class, piece = e.piece, specs = {}, seen = {} }
				groups[key] = g
				order[#order + 1] = g
			end
			if not g.seen[e.spec] then
				g.seen[e.spec] = true
				g.specs[#g.specs + 1] = e.spec
			end
		end
	end
	local myClass = Bis.PlayerClass()
	table.sort(order, function(a, b)
		local mineA, mineB = a.file == myClass, b.file == myClass
		if mineA ~= mineB then
			return mineA
		end
		if a.class ~= b.class then
			return a.class < b.class
		end
		return (a.piece or "") < (b.piece or "")
	end)
	for _, g in ipairs(order) do
		lines[#lines + 1] = { string.format("%s%s|r: %s%s", classColor(g.file), g.class, table.concat(g.specs, ", "),
			g.piece and (" |cff888888- " .. g.piece .. "|r") or ""), 0.85, 0.85, 0.85 }
	end
	return lines
end

function Bis:AddTooltipLines(tooltip, data)
	local id = data and data.id
	if not self:Enabled() or not tooltip or not tooltip.AddLine or SoT.raid.IsSecret(id) or type(id) ~= "number" then
		return
	end
	for _, line in ipairs(self:Lines(id)) do
		tooltip:AddLine(line[1], line[2], line[3], line[4], true)
	end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
	pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip, data)
		pcall(Bis.AddTooltipLines, Bis, tooltip, data)
	end)
end

function Bis:SetEnabled(on)
	SoTDB.bisTooltip = on
	SoT.Print("BiS lists on item tooltips: " .. (on and "on" or "off"))
end
