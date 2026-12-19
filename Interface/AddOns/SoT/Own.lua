-- The player's own BiS list, one item a slot. Made in the window's BiS tab
-- (Mine) or on the website's /me; per slot the newer edit wins.
--
--   SoTDB.ownBis[character][slot] = { id, name, at } - id 0: emptied
--   SoT_WebData.myOwnBis[character][slot] = the same from the website, with
--     status ("has" | "token" | "missing")
--
-- Up: Own:Export() goes with the character (Characters\Export.lua,
-- characters[name].ownBis), which SoT Companion uploads as it is.
-- Slot keys are the website's (Services\Bis\OwnBis::SLOTS).

local _, SoT = ...
local Bis = SoT.bis

local Own = {}
SoT.own = Own

Own.SLOTS = {
	{ key = "head", label = "Head" }, { key = "neck", label = "Neck" }, { key = "shoulder", label = "Shoulder" },
	{ key = "back", label = "Back" }, { key = "chest", label = "Chest" }, { key = "wrist", label = "Wrist" },
	{ key = "hands", label = "Hands" }, { key = "waist", label = "Waist" }, { key = "legs", label = "Legs" },
	{ key = "feet", label = "Feet" }, { key = "ring1", label = "Ring" }, { key = "ring2", label = "Ring" },
	{ key = "trinket1", label = "Trinket" }, { key = "trinket2", label = "Trinket" },
	{ key = "mainHand", label = "Main Hand" }, { key = "offHand", label = "Off Hand" }, { key = "ranged", label = "Ranged" },
}

-- C_Item.GetItemInfoInstant's equipLoc -> the slots it goes in, the usual
-- one first.
local FITS = {
	INVTYPE_HEAD = { "head" }, INVTYPE_NECK = { "neck" }, INVTYPE_SHOULDER = { "shoulder" }, INVTYPE_CLOAK = { "back" },
	INVTYPE_CHEST = { "chest" }, INVTYPE_ROBE = { "chest" }, INVTYPE_WRIST = { "wrist" }, INVTYPE_HAND = { "hands" },
	INVTYPE_WAIST = { "waist" }, INVTYPE_LEGS = { "legs" }, INVTYPE_FEET = { "feet" },
	INVTYPE_FINGER = { "ring1", "ring2" }, INVTYPE_TRINKET = { "trinket1", "trinket2" },
	INVTYPE_WEAPON = { "mainHand", "offHand" }, INVTYPE_2HWEAPON = { "mainHand", "offHand" },
	INVTYPE_WEAPONMAINHAND = { "mainHand" }, INVTYPE_WEAPONOFFHAND = { "offHand" }, INVTYPE_HOLDABLE = { "offHand" },
	INVTYPE_SHIELD = { "offHand" }, INVTYPE_RANGED = { "ranged" }, INVTYPE_RANGEDRIGHT = { "ranged" },
	INVTYPE_THROWN = { "ranged" }, INVTYPE_RELIC = { "ranged" },
}

local function me()
	return SoT.raid.UnitFullName("player")
end

local function valid(entry)
	return type(entry) == "table" and type(entry.id) == "number" and type(entry.at) == "number" and entry or nil
end

local function webSlot(name, key)
	local data = SoT_WebData
	local lists = type(data) == "table" and type(data.myOwnBis) == "table" and data.myOwnBis
	local mine = lists and lists[name]
	return type(mine) == "table" and valid(mine[key]) or nil
end

-- The slot's newest edit, here or on the website; nil: never set.
local function slotOf(name, key)
	local here = SoTDB.ownBis and SoTDB.ownBis[name] and valid(SoTDB.ownBis[name][key])
	local web = webSlot(name, key)
	if here and web then
		return web.at > here.at and web or here
	end
	return here or web
end

-- What the website's lists know of an item: itemID -> { id, name, key,
-- source, zone, token, enchant, own = it's on a list of this class }. The
-- guild's lists of the own class first. SoT_WebData only changes at /reload.
local index
local function known()
	if index then
		return index
	end
	index = {}
	local data = type(SoT_WebData) == "table" and SoT_WebData or {}
	local class = Bis.PlayerClass()
	local function add(item, key, own)
		if type(item) == "table" and type(item.id) == "number" and not index[item.id] then
			index[item.id] = { id = item.id, name = item.name, key = key, source = item.source, zone = item.zone,
				token = item.token, enchant = item.enchant, own = own }
		end
	end
	for _, own in ipairs({ true, false }) do
		for _, source in ipairs({ "bisLists", "wowheadLists" }) do
			for _, list in ipairs(type(data[source]) == "table" and data[source] or {}) do
				if (Bis.ClassFile(list.class) == class) == own then
					for _, item in ipairs(list.items or {}) do
						add(item, item.key, own)
						for _, alt in ipairs(type(item.alts) == "table" and item.alts or {}) do
							add(alt, item.key, own)
						end
					end
				end
			end
		end
	end
	return index
end

-- "has" | "token" | "missing"
local function statusOf(key, id)
	if Bis.Owned(id) then
		return "has"
	end
	local web = webSlot(me(), key)
	if web and web.id == id and (web.status == "has" or web.status == "token") then
		return web.status
	end
	return Bis:Mine(id) or Bis:OffMine(id) or "missing"
end

-- Every slot: { key, slot = its label, id, name, status, source, ... }, an
-- empty one without id. The second value: how many have an item.
function Own:Slots()
	local out, filled = {}, 0
	local name = me()
	for i, slot in ipairs(self.SLOTS) do
		local entry = name and slotOf(name, slot.key)
		local row = { key = slot.key, slot = slot.label }
		if entry and entry.id > 0 then
			local info = known()[entry.id] or {}
			row.id, row.name = entry.id, entry.name or info.name
			row.source, row.zone, row.token, row.enchant = info.source, info.zone, info.token, info.enchant
			row.status = statusOf(slot.key, entry.id)
			filled = filled + 1
		end
		out[i] = row
	end
	return out, filled
end

-- As the guild's lists: { spec, items }, only the slots with an item; nil
-- when the player has none.
function Own:List()
	local slots, filled = self:Slots()
	if filled == 0 then
		return nil
	end
	local items = {}
	for _, row in ipairs(slots) do
		if row.id then
			items[#items + 1] = row
		end
	end
	return { spec = "Mine", own = true, items = items }
end

-- For the website: every slot ever set, in slot order; nil: none.
function Own:Export(name)
	name = name or me()
	local out = {}
	for _, slot in ipairs(self.SLOTS) do
		local entry = name and slotOf(name, slot.key)
		if entry then
			local row = { slot = slot.key, itemId = entry.id, at = entry.at }
			if entry.id > 0 then
				local itemName, _, quality = C_Item.GetItemInfo(entry.id)
				row.name = itemName or entry.name
				row.quality = quality and SoT.chars and SoT.chars.ITEM_QUALITY_NAMES and SoT.chars.ITEM_QUALITY_NAMES[quality]
				row.iconId = C_Item.GetItemIconByID(entry.id)
			end
			out[#out + 1] = row
		end
	end
	return #out > 0 and out or nil
end

-- id nil or 0 empties the slot.
function Own:Set(key, id, itemName)
	local name = me()
	if not name then
		return
	end
	local before = slotOf(name, key)
	SoTDB.ownBis = SoTDB.ownBis or {}
	SoTDB.ownBis[name] = SoTDB.ownBis[name] or {}
	-- After the edit it replaces, also when the website's clock is ahead.
	SoTDB.ownBis[name][key] = { id = id or 0, name = itemName, at = math.max(time(), before and before.at + 1 or 0) }
	-- Into the saved character right away: it needs no new save of the gear.
	local saved = SoTDB.chars and SoTDB.chars.characters and SoTDB.chars.characters[name]
	if saved then
		saved.ownBis = self:Export(name)
	end
end

-- Tooltip addons show an Icon ID beside the item's ID: easy to mix up.
function Own.Unknown(id)
	return "No item has ID " .. id .. ". Use the tooltip's \"ID\", not its \"Icon ID\"."
end

-- Puts the item in its slot: `picked` when it fits there, else its usual one
-- (of two, the empty one). Returns the slot's key, or nil and why not.
function Own:Add(id, picked)
	local itemID, _, _, equipLoc = C_Item.GetItemInfoInstant(id)
	if not itemID then
		return nil, Own.Unknown(id)
	end
	local fits = FITS[equipLoc]
	if not fits then
		return nil, "That item can't be worn in a BiS slot."
	end
	local key = fits[1]
	if fits[2] then
		local first, second = slotOf(me(), fits[1]), slotOf(me(), fits[2])
		if equipLoc ~= "INVTYPE_2HWEAPON" and first and first.id > 0 and not (second and second.id > 0) then
			key = fits[2]
		end
		if picked == fits[1] or picked == fits[2] then
			key = picked
		end
	end
	local itemName = C_Item.GetItemInfo(itemID) or (known()[itemID] and known()[itemID].name)
	if not itemName then
		pcall(C_Item.RequestLoadItemDataByID, itemID)
	end
	self:Set(key, itemID, itemName)
	return key
end

-- Starts over from a guild or Wowhead list: its first item of each slot (two
-- rings and trinkets). False: the website's data is from before it had this.
function Own:Copy(list)
	local bySlot = {}
	for _, item in ipairs(list.items or {}) do
		if item.key then
			bySlot[item.key] = bySlot[item.key] or {}
			table.insert(bySlot[item.key], item)
		end
	end
	if not next(bySlot) then
		return false
	end
	for _, slot in ipairs(self.SLOTS) do
		local base, nth = slot.key:match("^(%a+)(%d?)$")
		local item = bySlot[base] and bySlot[base][tonumber(nth) or 1]
		self:Set(slot.key, item and item.id, item and item.name)
	end
	return true
end

-- Items by an item link, an ID or a part of the name. The client can't look
-- up every item by name: names only find what is on the website's lists.
-- A number that is no item's ID is tried as an icon's ID, on the same lists.
-- `picked`: only that slot's items, for names and icons.
function Own:Search(text, max, picked)
	local id = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
	if id and (known()[id] or C_Item.GetItemInfoInstant(id)) then
		return { known()[id] or { id = id } }
	end
	local word = text:lower():match("^%s*(.-)%s*$")
	if not id and #word < 2 then
		return {}
	end
	local base = picked and picked:match("^%a+")
	local out = {}
	for _, item in pairs(known()) do
		local hit
		if id then
			hit = C_Item.GetItemIconByID(item.id) == id
		else
			hit = type(item.name) == "string" and item.name:lower():find(word, 1, true)
		end
		if hit and (not base or item.key == base) then
			out[#out + 1] = item
		end
	end
	table.sort(out, function(a, b)
		if a.own ~= b.own then
			return a.own
		end
		if a.name ~= b.name then
			return (a.name or "") < (b.name or "")
		end
		return a.id < b.id
	end)
	for i = #out, max + 1, -1 do
		out[i] = nil
	end
	return out
end

-- For the website: which items of the class's lists (T1 tokens too) and of the
-- own list the character has - worn, in the bags or in the bank. Only those:
-- nothing else of the bags leaves the game. nil: no lists to go by.
function Own:Has(name)
	local class, ids = Bis.PlayerClass(), {}
	for id, item in pairs(known()) do
		ids[id] = item.own or nil
	end
	local bis = type(SoT_WebData) == "table" and type(SoT_WebData.bis) == "table" and SoT_WebData.bis or {}
	for id, entries in pairs(bis) do
		for _, entry in ipairs(type(entries) == "table" and entries or {}) do
			if type(id) == "number" and Bis.ClassFile(entry.class) == class then
				ids[id] = true
			end
		end
	end
	for _, slot in ipairs(self.SLOTS) do
		local entry = slotOf(name, slot.key)
		if entry and entry.id > 0 then
			ids[entry.id] = true
		end
	end
	if not next(ids) then
		return nil
	end
	local out = {}
	for id in pairs(ids) do
		if Bis.Owned(id) then
			out[#out + 1] = id
		end
	end
	table.sort(out)
	return out
end

-- Bags and bank change without a save of the character: kept up to date here.
local waiting = false
local watcher = CreateFrame("Frame")
watcher:SetScript("OnEvent", function()
	if waiting then
		return
	end
	waiting = true
	C_Timer.After(5, function()
		waiting = false
		local name = me()
		local saved = name and SoTDB.chars and SoTDB.chars.characters and SoTDB.chars.characters[name]
		if saved then
			saved.hasBis = Own:Has(name) or saved.hasBis
		end
	end)
end)
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED" }) do
	pcall(watcher.RegisterEvent, watcher, event)
end

-- The status of an item that is on the own list; nil: it isn't.
function Own:Mine(itemID)
	local name = me()
	for _, slot in ipairs(name and self.SLOTS or {}) do
		local entry = slotOf(name, slot.key)
		if entry and entry.id == itemID then
			return statusOf(slot.key, itemID)
		end
	end
	return nil
end
