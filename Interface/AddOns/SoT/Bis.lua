-- The guild's BiS lists on item tooltips. The data is the website's
-- (SoT_WebData, written into WebData.lua by SoT Companion):
--   bis[itemID]  = { { class = "Warrior", spec = "Fury 2H", slot = "Head",
--                  piece = "Crown..." }, ... } - a T1 token says which piece
--                  it buys
--   myBis[name]  = { spec = "Fury 2H", items = { [itemID] = "has" | "token"
--                  | "missing" }, off = { spec, items } } - the player's own
--                  characters; off: the off-spec's list, when one is
--                  picked, offAt: when (there or here, the newer pick wins)
--   SoTDB.offBis[name] = { spec = "Arms" | "" (none), at } - picked here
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

-- Icons, as text. Classes: the client's classicon-<class> atlases (ForeverPlus
-- draws the same ones). Specs: the talent trees' icons as in WoWForeverBiS and
-- ForeverAuras; a list that is one build of a tree gets that build's ability.
local ICONS = "Interface\\Icons\\"
local SPEC_ICONS = {
	WARRIOR = { Arms = "Ability_Warrior_SavageBlow", Fury = "Ability_Warrior_InnerRage",
		["Fury 2H"] = "Ability_Warrior_InnerRage", Protection = "Ability_Warrior_DefensiveStance" },
	PALADIN = { Holy = "Spell_Holy_HolyBolt", Protection = "Spell_Holy_DevotionAura", Retribution = "Spell_Holy_AuraOfLight" },
	HUNTER = { ["Beast Mastery"] = "Ability_Hunter_BeastTaming", Marksmanship = "Ability_Marksmanship",
		Turret = "Ability_Marksmanship", Survival = "Ability_Hunter_SwiftStrike", Weave = "Ability_Hunter_SwiftStrike",
		["Survival Weaving"] = "Ability_Hunter_SwiftStrike", ["Survival Melee"] = "Ability_Hunter_SwiftStrike",
		Melee = "Ability_Hunter_SwiftStrike" },
	ROGUE = { Assassination = "Ability_Rogue_Eviscerate", Mutilate = "Ability_Rogue_ShadowStrikes", Combat = "Ability_BackStab",
		Backstab = "Ability_BackStab", ["Sinister Strike"] = "Spell_Shadow_RitualOfSacrifice", Subtlety = "Ability_Stealth",
		Hemorrhage = "Spell_Shadow_LifeDrain" },
	PRIEST = { Discipline = "Spell_Holy_WordFortitude", Holy = "Spell_Holy_GuardianSpirit", Shadow = "Spell_Shadow_ShadowWordPain" },
	SHAMAN = { Elemental = "Spell_Nature_Lightning", Enhancement = "Spell_Nature_LightningShield",
		Restoration = "Spell_Nature_MagicImmunity" },
	MAGE = { Arcane = "Spell_Holy_MagicalSentry", Fire = "Spell_Fire_FireBolt02", Frost = "Spell_Frost_FrostBolt02" },
	WARLOCK = { Affliction = "Spell_Shadow_DeathCoil", Demonology = "Spell_Shadow_Metamorphosis",
		["Demo Shadow"] = "Spell_Shadow_Metamorphosis", ["Demo Fire"] = "Spell_Fire_FireBolt02",
		Destruction = "Spell_Shadow_RainOfFire" },
	DRUID = { Balance = "Spell_Nature_StarFall", ["Feral Combat"] = "Ability_Druid_CatForm", ["Feral DPS"] = "Ability_Druid_CatForm",
		["Feral Tank"] = "Ability_Racial_BearForm", Restoration = "Spell_Nature_HealingTouch" },
}

-- "" when the client has no such atlas.
function Bis.ClassIcon(name, size)
	local file = classFile(name)
	local atlas = file and "classicon-" .. file:lower()
	local ok, info = pcall(function()
		return atlas and C_Texture.GetAtlasInfo(atlas)
	end)
	return ok and info and string.format("|A:%s:%d:%d|a ", atlas, size, size) or ""
end

-- "" for a list this version doesn't know. Cropped: no icon border.
function Bis.SpecIcon(class, spec, size)
	local icons = SPEC_ICONS[classFile(class) or ""]
	local icon = icons and icons[spec]
	return icon and string.format("|T%s%s:%d:%d:0:0:64:64:5:59:5:59|t ", ICONS, icon, size, size) or ""
end

-- The website's slot names -> inventory slots. Rings, trinkets and swap
-- weapons are left out: the lists have no enchants there, or the item isn't
-- the worn one.
local INVENTORY = {
	Head = 1, Neck = 2, Shoulder = 3, Chest = 5, Waist = 6, Legs = 7, Feet = 8, Wrist = 9, Hands = 10, Back = 15,
	["Main Hand"] = 16, ["Two-Hand"] = 16, ["Off Hand"] = 17, Ranged = 18,
}
local ENCHANT_LINE = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent or 15

-- itemID -> { bag, slot, link } of what is in the bags; read once a frame.
local inBags, readAt
local function bagItems()
	if inBags and readAt == GetTime() then
		return inBags
	end
	inBags, readAt = {}, GetTime()
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local link = C_Container.GetContainerItemLink(bag, slot)
			local id = not SoT.raid.IsSecret(link) and link and tonumber(link:match("item:(%d+)"))
			if id and not inBags[id] then
				inBags[id] = { bag = bag, slot = slot, link = link }
			end
		end
	end
	return inBags
end

-- The enchant of the list's item where the character has it - worn or in the
-- bags (another spec's gear) - else of what is worn in its slot: nil - can't tell, "empty" -
-- nothing worn, "none" - not enchanted, "enchanted" and its text if the
-- tooltip has it ("+8 Agility"). Whether it's the list's own enchant can't be
-- told: the list has names, the game effects. "bank": it's there, and its link
-- can't be read from here. The third value: it was found in the bags.
function Bis:WornEnchant(slotName, itemID)
	local slot = INVENTORY[slotName]
	if not slot then
		return nil
	end
	local link = GetInventoryItemLink("player", slot)
	if SoT.raid.IsSecret(link) then
		return nil
	end
	local bagged
	if itemID and not (link and tonumber(link:match("item:(%d+)")) == itemID) then
		bagged = bagItems()[itemID]
		if bagged then
			link = bagged.link
		elseif Bis.Owned(itemID) then
			return "bank"
		end
	end
	if not link then
		return "empty"
	end
	local enchant = tonumber((link:match("item:%d+:(%d*)")))
	if not enchant or enchant == 0 then
		return "none", nil, bagged ~= nil
	end
	local ok, data
	if bagged then
		ok, data = pcall(C_TooltipInfo.GetBagItem, bagged.bag, bagged.slot)
	else
		ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
	end
	for _, line in ipairs(ok and type(data) == "table" and data.lines or {}) do
		if line.type == ENCHANT_LINE and not SoT.raid.IsSecret(line.leftText) then
			return "enchanted", line.leftText, bagged ~= nil
		end
	end
	return "enchanted", nil, bagged ~= nil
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

Bis.Owned = owned

-- Where the item is now: "equipped" | "bags" | "bank"; nil: not on this
-- character (the website can still know it won or wore it).
function Bis.Where(itemID)
	for slot = 1, 18 do
		local link = GetInventoryItemLink("player", slot)
		if not SoT.raid.IsSecret(link) and link and tonumber(link:match("item:(%d+)")) == itemID then
			return "equipped"
		end
	end
	if bagItems()[itemID] then
		return "bags"
	end
	return owned(itemID) and "bank" or nil
end

-- The list the website has this character on; nil: none.
local function myList()
	local mine = webTable("myBis")
	local name = mine and SoT.raid.UnitFullName("player")
	local list = name and mine[name]
	return type(list) == "table" and list or nil
end

-- A list picked here, until the website answers with it: every item missing
-- (statusIn sees what the character has).
local pickedSpec, pickedItems
local function itemsOf(spec)
	if pickedSpec == spec then
		return pickedItems
	end
	local items = {}
	for _, list in ipairs(webTable("bisLists") or {}) do
		if list.spec == spec and classFile(list.class) == Bis.PlayerClass() then
			for _, item in ipairs(list.items or {}) do
				items[item.id] = "missing"
			end
		end
	end
	pickedSpec, pickedItems = spec, items
	return items
end

-- The pick made here when it is the newer one; nil: the website's counts.
local function offHere(name)
	local mine = name and SoTDB and SoTDB.offBis and SoTDB.offBis[name]
	local web = webTable("myBis")
	web = web and web[name]
	local webAt = type(web) == "table" and type(web.offAt) == "number" and web.offAt or 0
	return type(mine) == "table" and mine.at > webAt and mine or nil, webAt
end

-- { spec, items } of the off-spec; nil: none, or the list it follows anyway.
local function myOff()
	local list = myList()
	local off = list and type(list.off) == "table" and list.off or nil
	local here = offHere(SoT.raid.UnitFullName("player"))
	if here and here.spec == "" then
		return nil
	elseif here and not (off and off.spec == here.spec) then
		off = { spec = here.spec, items = itemsOf(here.spec) }
	end
	return off and not (list and off.spec == list.spec) and off or nil
end

function Bis:MySpec()
	local list = myList()
	return list and list.spec
end

function Bis:OffSpec()
	local off = myOff()
	return off and off.spec
end

-- nil: no off-spec. Goes to the website with the character.
function Bis:PickOff(spec)
	local name = SoT.raid.UnitFullName("player")
	if not name then
		return
	end
	local _, webAt = offHere(name)
	SoTDB.offBis = SoTDB.offBis or {}
	SoTDB.offBis[name] = { spec = spec or "", at = math.max(time(), webAt + 1) }
	local saved = SoTDB.chars and SoTDB.chars.characters and SoTDB.chars.characters[name]
	if saved then
		saved.offBis = self:ExportOff(name)
	end
end

function Bis:ExportOff(name)
	local here = offHere(name)
	return here and { spec = here.spec, at = here.at } or nil
end

-- The whole list this character is on ({ class, spec, items }), or its
-- off-spec's; nil: none.
function Bis:MyList(off)
	local spec, class = self:MySpec(), Bis.PlayerClass()
	if off then
		spec = self:OffSpec()
	end
	for _, list in ipairs(spec and webTable("bisLists") or {}) do
		if list.spec == spec and classFile(list.class) == class and type(list.items) == "table" then
			return list
		end
	end
	return nil
end

-- "has" | "token" | "missing" and the list's name; nil when the item isn't
-- on this character's list.
local function statusIn(list, itemID)
	local status = list and type(list.items) == "table" and list.items[itemID]
	if not STATUS[status] then
		return nil
	end
	if status == "missing" and owned(itemID) then
		status = "has"
	end
	return status, list.spec
end

function Bis:Mine(itemID)
	return statusIn(myList(), itemID)
end

-- The same for the off-spec's list.
function Bis:OffMine(itemID)
	return statusIn(myOff(), itemID)
end

-- The same for any list: of one this character isn't on, by what it has now
-- (worn, bags, bank).
function Bis:Status(itemID)
	return self:Mine(itemID) or self:OffMine(itemID) or owned(itemID) and "has" or "missing"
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
	local offStatus, offSpec = self:OffMine(itemID)
	if status then
		local s = STATUS[status]
		lines[1] = { string.format("SoT BiS (%s): %s", spec, s[1]), s[2], s[3], s[4] }
	end
	if offStatus then
		local s = STATUS[offStatus]
		lines[#lines + 1] = { string.format("SoT BiS off-spec (%s): %s", offSpec, s[1]), s[2], s[3], s[4] }
	end
	if #lines == 0 then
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
	local own = SoT.own and SoT.own:Mine(id)
	if own then
		local s = STATUS[own]
		tooltip:AddLine("On your own list: " .. s[1], s[2], s[3], s[4], true)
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
