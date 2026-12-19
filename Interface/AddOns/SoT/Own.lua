-- The player's own BiS lists ("Fury", "PvP"), up to MAX a character, one item
-- a slot. Made in the window's BiS tab (Mine) or on the website's /me; per
-- name and per slot the newer edit wins, and a deleted list stays deleted.
--
--   SoTDB.ownLists[character][uid] = { name, made, at (of the name), slots =
--     { [slot] = { id, name, at } - id 0: emptied } } | { deleted = true, at }
--   SoT_WebData.myOwnLists[character] = { { uid, name, made, at, slots } |
--     { uid, deleted } } from the website; its slots have a status ("has" |
--     "token" | "missing")
--
-- Up: Own:Export() goes with the character (Characters\Export.lua,
-- characters[name].ownBisLists), which SoT Companion uploads as it is.
-- Slot keys and the limits are the website's (Services\Bis\OwnBis).

local _, SoT = ...
local L = SoT.L
local Bis = SoT.bis

local Own = {}
SoT.own = Own

Own.MAX = 10
Own.NAME_LENGTH = 30
local MAX_DELETED = 50
local KEEP_DELETED = 30 * 86400 -- seconds, for a list the website never had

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

-- The first `n` letters (UTF-8).
function Own.Short(text, n)
	local out, count = {}, 0
	for letter in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		count = count + 1
		if count > n then
			return table.concat(out) .. ".."
		end
		out[count] = letter
	end
	return text
end

-- "|" starts a colour or a picture in the game's texts.
local function cleanName(text)
	text = (text or ""):gsub("[|%c]", ""):match("^%s*(.-)%s*$")
	local short = Own.Short(text, Own.NAME_LENGTH)
	if short ~= text then
		short = short:sub(1, -3):match("^(.-)%s*$")
	end
	return short ~= "" and short or L("My list")
end

-- uid -> the website's answer about the character's lists.
local function webLists(name)
	local data = SoT_WebData
	local all = type(data) == "table" and type(data.myOwnLists) == "table" and data.myOwnLists
	local mine, out = all and name and all[name], {}
	for _, list in ipairs(type(mine) == "table" and mine or {}) do
		if type(list) == "table" and type(list.uid) == "string" then
			out[list.uid] = list
		end
	end
	return out
end

local function newUid(taken)
	local uid
	repeat
		uid = string.format("g%08x%04x", time(), math.random(0, 65535))
	until not taken[uid]
	return uid
end

-- uid -> what was made or changed here.
local function hereLists(name)
	SoTDB.ownLists = SoTDB.ownLists or {}
	local lists = SoTDB.ownLists[name] or {}
	SoTDB.ownLists[name] = lists
	-- Before 1.12.0: one list, without a name.
	local old = SoTDB.ownBis and SoTDB.ownBis[name]
	if old then
		SoTDB.ownBis[name] = nil
		local slots, filled = {}, false
		for key, entry in pairs(old) do
			slots[key] = valid(entry)
			filled = filled or valid(entry) ~= nil and entry.id > 0
		end
		if filled then
			lists[newUid(lists)] = { name = L("My list"), made = time(), at = time(), slots = slots }
		end
	end
	return lists
end

-- The character's lists, the oldest first: { uid, name, made, at, here, web }.
-- The first one is open when nothing was picked.
function Own:Lists(name)
	name = name or me()
	local out = {}
	if not name then
		return out
	end
	local here, web = hereLists(name), webLists(name)
	local function add(uid)
		local h, w = here[uid], web[uid]
		if h and h.deleted or w and w.deleted then
			return
		end
		local newer = h and w and ((w.at or 0) > (h.at or 0) and w or h) or h or w
		out[#out + 1] = { uid = uid, name = newer.name or L("My list"), at = newer.at or 0,
			made = w and w.made or h and h.made or 0, here = h, web = w }
	end
	for uid in pairs(here) do
		add(uid)
	end
	for uid in pairs(web) do
		if not here[uid] then
			add(uid)
		end
	end
	table.sort(out, function(a, b)
		if a.made ~= b.made then
			return a.made < b.made
		end
		return a.uid < b.uid
	end)
	return out
end

-- One of them, by uid; nil: there is no such list.
function Own:Get(uid, name)
	for _, list in ipairs(uid and self:Lists(name) or {}) do
		if list.uid == uid then
			return list
		end
	end
	return nil
end

local function webSlot(list, key)
	local slots = list.web and list.web.slots
	return type(slots) == "table" and valid(slots[key]) or nil
end

-- The slot's newest edit, here or on the website; nil: never set.
local function slotOf(list, key)
	local here = list.here and valid(list.here.slots[key])
	local web = webSlot(list, key)
	if here and web then
		return web.at > here.at and web or here
	end
	return here or web
end

-- Into the saved character right away: it needs no new save of the gear.
local function changed(name)
	local saved = SoTDB.chars and SoTDB.chars.characters and SoTDB.chars.characters[name]
	if saved then
		saved.ownBisLists = Own:Export(name)
	end
end

-- The list's part that is kept here, to change it.
local function hereOf(name, list)
	local here = hereLists(name)
	if not here[list.uid] then
		here[list.uid] = { name = list.name, made = list.made, at = list.at, slots = {} }
	end
	return here[list.uid]
end

-- "Fury", and "Fury 2" when there is one.
local function freeName(wanted)
	local taken = {}
	for _, list in ipairs(Own:Lists()) do
		taken[list.name] = true
	end
	wanted = cleanName(wanted)
	local name, n = wanted, 2
	while taken[name] do
		local base = Own.Short(wanted, Own.NAME_LENGTH - 3)
		name = (base == wanted and base or base:sub(1, -3)) .. " " .. n
		n = n + 1
	end
	return name
end

-- items: { [slot] = { id, name } }. Returns the new list's uid, or nil and
-- why not.
function Own:Create(wanted, items)
	local name = me()
	if not name then
		return nil, L("Your character isn't known yet, try again in a moment.")
	end
	if #self:Lists() >= self.MAX then
		return nil, string.format(SoT.L("You have %d lists: delete one first."), self.MAX)
	end
	local here, now = hereLists(name), time()
	local uid = newUid(here)
	local slots = {}
	for key, item in pairs(items or {}) do
		slots[key] = { id = item.id, name = item.name, at = now }
	end
	-- `made` after the last one's: they stay in the order they were made.
	local lists = self:Lists()
	local last = lists[#lists]
	here[uid] = { name = freeName(wanted), made = math.max(now, last and last.made + 1 or 0), at = now, slots = slots }
	changed(name)
	return uid
end

function Own:Rename(uid, wanted)
	local name, list = me(), self:Get(uid)
	if not list or cleanName(wanted) == list.name then
		return
	end
	local here = hereOf(name, list)
	here.name, here.at = cleanName(wanted), math.max(time(), list.at + 1)
	changed(name)
end

function Own:Delete(uid)
	local name = me()
	if name and self:Get(uid) then
		hereLists(name)[uid] = { deleted = true, at = time() }
		changed(name)
	end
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
	-- The guides' lists only have IDs; guideItems says what they are.
	local guideItems = type(data.guideItems) == "table" and data.guideItems or {}
	local function addGuide(item, key, own)
		local info = guideItems[item.id]
		if info then
			add({ id = item.id, name = info.name, source = info.source }, key, own)
		end
	end
	for _, own in ipairs({ true, false }) do
		for _, source in ipairs({ "bisLists", "guideLists" }) do
			local put = source == "guideLists" and addGuide or add
			for _, list in ipairs(type(data[source]) == "table" and data[source] or {}) do
				if (Bis.ClassFile(list.class) == class) == own then
					for _, item in ipairs(list.items or {}) do
						put(item, item.key, own)
						for _, alt in ipairs(type(item.alts) == "table" and item.alts or {}) do
							put(alt, item.key, own)
						end
					end
				end
			end
		end
	end
	return index
end

-- "has" | "token" | "missing"
local function statusOf(list, key, id)
	if Bis.Owned(id) then
		return "has"
	end
	local web = webSlot(list, key)
	if web and web.id == id and (web.status == "has" or web.status == "token") then
		return web.status
	end
	return Bis:Mine(id) or "missing"
end

-- Every slot of a list: { key, slot = its label, id, name, status, source,
-- ... }, an empty one without id. The second value: how many have an item.
-- No such list: every slot empty.
function Own:Slots(uid)
	local out, filled = {}, 0
	local list = self:Get(uid)
	for i, slot in ipairs(self.SLOTS) do
		local entry = list and slotOf(list, slot.key)
		local row = { key = slot.key, slot = slot.label }
		if entry and entry.id > 0 then
			local info = known()[entry.id] or {}
			row.id, row.name = entry.id, entry.name or info.name
			row.source, row.zone, row.token, row.enchant = info.source, info.zone, info.token, info.enchant
			row.status = statusOf(list, slot.key, entry.id)
			filled = filled + 1
		end
		out[i] = row
	end
	return out, filled
end

-- As the guild's lists: { spec = its name, items }, only the slots with an
-- item; nil: no such list, or an empty one.
function Own:List(uid)
	local list = self:Get(uid)
	local slots, filled = self:Slots(uid)
	if not list or filled == 0 then
		return nil
	end
	local items = {}
	for _, row in ipairs(slots) do
		if row.id then
			items[#items + 1] = row
		end
	end
	return { spec = list.name, own = true, uid = uid, items = items }
end

-- For the website: every list with every slot ever set, in slot order, then
-- the deleted ones; nil: none.
function Own:Export(name)
	name = name or me()
	if not name then
		return nil
	end
	local out = {}
	for _, list in ipairs(self:Lists(name)) do
		local slots = {}
		for _, slot in ipairs(self.SLOTS) do
			local entry = slotOf(list, slot.key)
			if entry then
				local row = { slot = slot.key, itemId = entry.id, at = entry.at }
				if entry.id > 0 then
					local itemName, _, quality = C_Item.GetItemInfo(entry.id)
					row.name = itemName or entry.name
					row.quality = quality and SoT.chars and SoT.chars.ITEM_QUALITY_NAMES and SoT.chars.ITEM_QUALITY_NAMES[quality]
					row.iconId = C_Item.GetItemIconByID(entry.id)
				end
				slots[#slots + 1] = row
			end
		end
		out[#out + 1] = { uid = list.uid, name = list.name, made = list.made, at = list.at, slots = slots }
	end
	-- Deleted on the website: nothing to keep here. Deleted here: kept until
	-- the website says so too, or long enough that it never had the list.
	local here, web, deleted = hereLists(name), webLists(name), {}
	for uid, w in pairs(web) do
		if w.deleted then
			here[uid] = nil
		end
	end
	for uid, h in pairs(here) do
		if h.deleted and not web[uid] and h.at < time() - KEEP_DELETED then
			here[uid] = nil
		elseif h.deleted then
			deleted[#deleted + 1] = { uid = uid, deleted = true, at = h.at }
		end
	end
	table.sort(deleted, function(a, b)
		return a.at > b.at
	end)
	for i = 1, math.min(#deleted, MAX_DELETED) do
		out[#out + 1] = deleted[i]
	end
	return #out > 0 and out or nil
end

-- id nil or 0 empties the slot.
function Own:Set(uid, key, id, itemName)
	local name, list = me(), self:Get(uid)
	if not list then
		return
	end
	local before = slotOf(list, key)
	-- After the edit it replaces, also when the website's clock is ahead.
	hereOf(name, list).slots[key] = { id = id or 0, name = itemName, at = math.max(time(), before and before.at + 1 or 0) }
	changed(name)
end

-- Tooltip addons show an Icon ID beside the item's ID: easy to mix up.
function Own.Unknown(id)
	return string.format(SoT.L("No item has ID %s. Use the tooltip's \"ID\", not its \"Icon ID\"."), id)
end

-- Where the item would go on an own list: { { key, replaces = the item there
-- now, if any } }, of two slots the empty one, both when neither is. Empty:
-- it can't be worn. The second value: it is on the list already.
function Own:Places(uid, id)
	local itemID, _, _, equipLoc = C_Item.GetItemInfoInstant(id)
	local now, out = {}, {}
	for _, row in ipairs(self:Slots(uid)) do
		now[row.key] = row.id and row or nil
	end
	local fits = itemID and FITS[equipLoc] or {}
	for _, key in ipairs(fits) do
		if now[key] and now[key].id == itemID then
			return out, true
		end
	end
	for _, key in ipairs(fits) do
		if not now[key] and not (equipLoc == "INVTYPE_2HWEAPON" and key == "offHand") then
			return { { key = key } }, false
		end
		out[#out + 1] = { key = key, replaces = now[key] }
	end
	return out, false
end

-- Puts the item in its slot: `picked` when it fits there, else its usual one
-- (of two, the empty one). No such list (the player has none): into a new one.
-- Returns the slot's key and the list's uid, or nil and why not.
function Own:Add(uid, id, picked)
	local itemID, _, _, equipLoc = C_Item.GetItemInfoInstant(id)
	if not itemID then
		return nil, Own.Unknown(id)
	end
	local fits = FITS[equipLoc]
	if not fits then
		return nil, L("That item can't be worn in a BiS slot.")
	end
	local list = self:Get(uid)
	if not list then
		local made, why = self:Create(L("My list"))
		if not made then
			return nil, why
		end
		uid, list = made, self:Get(made)
	end
	local key = fits[1]
	if fits[2] then
		local first, second = slotOf(list, fits[1]), slotOf(list, fits[2])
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
	self:Set(uid, key, itemID, itemName)
	return key, uid
end

-- A new list from the guild's or a guide's one: its first item of each slot (two
-- rings and trinkets). Returns its uid, or nil and why not.
function Own:Copy(list, name)
	local bySlot = {}
	for _, item in ipairs(list.items or {}) do
		if item.key then
			bySlot[item.key] = bySlot[item.key] or {}
			table.insert(bySlot[item.key], item)
		end
	end
	if not next(bySlot) then
		return nil, L("The website's data is too old for this: open SoT Companion, then /reload.")
	end
	local items = {}
	for _, slot in ipairs(self.SLOTS) do
		local base, nth = slot.key:match("^(%a+)(%d?)$")
		items[slot.key] = bySlot[base] and bySlot[base][tonumber(nth) or 1]
	end
	return self:Create(name or list.spec, items)
end

-- A copy of an own list.
function Own:Duplicate(uid)
	local list, items = self:Get(uid), {}
	for _, row in ipairs(list and self:Slots(uid) or {}) do
		items[row.key] = row.id and row or nil
	end
	return self:Create(list and list.name, items)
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
-- own lists the character has - worn, in the bags or in the bank. Only those:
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
	for _, list in ipairs(self:Lists(name)) do
		for _, slot in ipairs(self.SLOTS) do
			local entry = slotOf(list, slot.key)
			if entry and entry.id > 0 then
				ids[entry.id] = true
			end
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

-- The gear in the bags and the bank -------------------------------------------

-- Good gear (green and up) of a range of bags: { { id, quality, level } }.
local function gearIn(first, last)
	local out = {}
	if not (C_Container and C_Container.GetContainerItemInfo) then
		return out
	end
	for bag = first, last do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local id = info and not SoT.raid.IsSecret(info.itemID) and info.itemID
			local _, _, _, equipLoc = C_Item.GetItemInfoInstant(id or 0)
			if id and FITS[equipLoc] and (info.quality or 0) >= 2 then
				local level = C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(info.hyperlink or id)
				out[#out + 1] = { id = id, level = level or 0 }
			end
		end
	end
	return out
end

-- The bank can only be read while it is open: remembered by character.
local bankOpen = false
local function saveBank()
	local tabs, name = Enum and Enum.BagIndex, me()
	if not bankOpen or not name or not (tabs and tabs.CharacterBankTab_1) then
		return
	end
	local last = tabs.CharacterBankTab_1
	while tabs["CharacterBankTab_" .. (last - tabs.CharacterBankTab_1 + 2)] do
		last = last + 1
	end
	SoTDB.bankGear = SoTDB.bankGear or {}
	SoTDB.bankGear[name] = gearIn(tabs.CharacterBankTab_1, last)
end

-- What the character wears: { { id, level, only } }; `only`: the one hand a
-- one-handed weapon is in.
local function wornGear()
	local out = {}
	for slot = 1, 18 do
		local link = slot ~= 4 and GetInventoryItemLink("player", slot) -- 4: the shirt
		local id = link and not SoT.raid.IsSecret(link) and tonumber(link:match("item:(%d+)"))
		if id then
			local level = C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link)
			out[#out + 1] = { id = id, level = level or 0, only = slot == 16 and "mainHand" or slot == 17 and "offHand" or nil }
		end
	end
	return out
end

-- { head = { { id, level, where = "equipped" | "bags" | "bank" } }, ring = ... }:
-- the character's gear for each slot, the highest item level first - what is
-- worn too, at its place, so swapping an item doesn't move the others.
function Own:Gear()
	local out, seen, name = {}, {}, me()
	local function add(items, where)
		for _, item in ipairs(items or {}) do
			local _, _, _, equipLoc = C_Item.GetItemInfoInstant(item.id)
			for _, key in ipairs(not seen[item.id] and FITS[equipLoc] or {}) do
				local slot = key:match("^%a+")
				local twice = key:match("2$") or equipLoc == "INVTYPE_2HWEAPON" and key == "offHand"
				if not twice and (not item.only or item.only == slot) then
					out[slot] = out[slot] or {}
					table.insert(out[slot], { id = item.id, level = item.level, where = where })
				end
			end
			seen[item.id] = true
		end
	end
	add(wornGear(), "equipped")
	add(gearIn(0, 4), "bags")
	add(name and SoTDB.bankGear and SoTDB.bankGear[name], "bank")
	for _, items in pairs(out) do
		table.sort(items, function(a, b)
			if a.level ~= b.level then
				return a.level > b.level
			end
			return a.id < b.id
		end)
	end
	return out
end

local bank = CreateFrame("Frame")
bank:SetScript("OnEvent", function(_, event)
	if event == "BANKFRAME_CLOSED" then
		bankOpen = false
		return
	end
	bankOpen = bankOpen or event == "BANKFRAME_OPENED"
	saveBank()
end)
for _, event in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED" }) do
	pcall(bank.RegisterEvent, bank, event)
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

-- The status of an item and the names of the own lists it is on; nil: none.
function Own:Mine(itemID)
	local status, names = nil, {}
	for _, list in ipairs(self:Lists()) do
		for _, slot in ipairs(self.SLOTS) do
			local entry = slotOf(list, slot.key)
			if entry and entry.id == itemID then
				local now = statusOf(list, slot.key, itemID)
				status = (not status or status == "missing") and now or status
				names[#names + 1] = list.name
				break
			end
		end
	end
	return status, names
end
