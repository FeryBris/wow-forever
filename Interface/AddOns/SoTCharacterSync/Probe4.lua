-- SoTCharacterSync probe 4: everything the game says about an item, for the
-- website's item data (web docs/TODO.md "Items from the game"). Blizzard's
-- API has no Forever items, so their data has to come from the client, like
-- quest names do. The icon is only a file ID in the game; the website maps
-- it to the icon's name (the public listfile), so that part isn't probed.
--
--   /sotchar probe4, wait for "done" (about 15 seconds), then /reload.
--
-- Part 1: every item worn or in a saved gear set - all item-by-ID / by-link
-- functions, the game's own tooltip lines included.
-- Part 2: a few items this character has most likely never seen (not in the
-- client cache): is the data there at once, does RequestLoadItemDataByID
-- answer (ITEM_DATA_LOAD_RESULT, GET_ITEM_INFO_RECEIVED), how fast, and what
-- is readable afterwards.
--
-- Saved to SoTCharacterSyncDB.probe4["First Last"].
--
-- APIs, all in the Forever API dump (ForeverAPIDump):
--   C_Item.GetItemInfo, GetItemInfoInstant, GetDetailedItemLevelInfo,
--   GetItemStats, GetItemSpell, GetItemQualityByID, GetItemIconByID,
--   IsItemDataCachedByID, RequestLoadItemDataByID, GetItemClassInfo,
--   GetItemSubClassInfo, C_TooltipInfo.GetItemByID, GetHyperlink;
--   events ITEM_DATA_LOAD_RESULT, GET_ITEM_INFO_RECEIVED

local _, ns = ...
local Capture, First = ns.Capture, ns.First

-- Vanilla items few characters have seen: Thunderfury, Ashkandi, Sulfuras,
-- Onyxia Hide Backpack, a Forever-only ID from the guild's own loot.
local UNSEEN = { 19019, 19364, 17182, 17966, 271202 }
local WAIT = 12 -- seconds for the load answers

local probe
local running = false

-- Everything the client offers for one item (link when we have one - it
-- carries enchant, suffix and the item's real level).
local function Details(id, link)
	local key = link or id
	local d = {
		itemInfo = Capture("C_Item.GetItemInfo", key),
		itemInfoInstant = Capture("C_Item.GetItemInfoInstant", id),
		detailedLevel = Capture("C_Item.GetDetailedItemLevelInfo", key),
		stats = Capture("C_Item.GetItemStats", link or ("item:" .. id)),
		spell = Capture("C_Item.GetItemSpell", key),
		quality = Capture("C_Item.GetItemQualityByID", id),
		icon = Capture("C_Item.GetItemIconByID", id),
		cached = Capture("C_Item.IsItemDataCachedByID", id),
		tooltipById = Capture("C_TooltipInfo.GetItemByID", id),
	}
	if link then
		d.tooltipByLink = Capture("C_TooltipInfo.GetHyperlink", link)
	end
	-- The class / subclass names for the IDs GetItemInfoInstant gave.
	local instant = d.itemInfoInstant.values
	local classId, subclassId = instant and instant[6], instant and instant[7]
	if type(classId) == "number" then
		d.className = Capture("C_Item.GetItemClassInfo", classId)
		if type(subclassId) == "number" then
			d.subclassName = Capture("C_Item.GetItemSubClassInfo", classId, subclassId)
		end
	end
	return d
end

-- Worn items and the items of every saved gear set, each once.
local function KnownItems()
	local items, seen = {}, {}
	local function add(id, link, source)
		if type(id) ~= "number" or seen[id] then
			return
		end
		seen[id] = true
		items[#items + 1] = { id = id, link = link, source = source }
	end
	for slot = 1, 19 do
		local link = First(Capture("GetInventoryItemLink", "player", slot))
		local id = link and tonumber(link:match("item:(%d+)"))
		add(id, link, "worn")
	end
	for _, setId in ipairs(First(Capture("C_EquipmentSet.GetEquipmentSetIDs")) or {}) do
		for _, id in pairs(First(Capture("C_EquipmentSet.GetItemIDs", setId)) or {}) do
			add(id, nil, "gear set")
		end
	end
	return items
end

local function Finish()
	running = false
	local p = probe.unseen
	for _, entry in ipairs(p) do
		entry.after = Details(entry.id)
	end
	SoTCharacterSyncDB.probe4 = SoTCharacterSyncDB.probe4 or {}
	SoTCharacterSyncDB.probe4[probe.meta.character] = probe
	local answered = 0
	for _, entry in ipairs(p) do
		if entry.loadResult then
			answered = answered + 1
		end
	end
	ns.Print(("done. %d known items recorded; %d unseen requested, %d answered. now /reload to save."):format(
		#probe.known, #p, answered))
end

local function Run()
	local first, last = UnitName("player")
	local name = (last and last ~= "") and (first .. " " .. last) or first
	probe = {
		meta = { character = name, at = time(), build = { GetBuildInfo() }, addonVersion = ns.VERSION },
		known = {},
		unseen = {},
	}

	-- Part 1: items the character has.
	for _, item in ipairs(KnownItems()) do
		probe.known[#probe.known + 1] = { id = item.id, link = item.link, source = item.source, details = Details(item.id, item.link) }
	end

	-- Part 2: items the client most likely hasn't cached.
	local started = GetTime()
	local byId = {}
	for _, id in ipairs(UNSEEN) do
		local entry = { id = id, before = Details(id) }
		probe.unseen[#probe.unseen + 1] = entry
		byId[id] = entry
	end
	ns.On("ITEM_DATA_LOAD_RESULT", function(_, itemId, success)
		local entry = running and byId[itemId]
		if entry and not entry.loadResult then
			entry.loadResult = { success = success == true, after = GetTime() - started }
		end
	end)
	ns.On("GET_ITEM_INFO_RECEIVED", function(_, itemId, success)
		local entry = running and byId[itemId]
		if entry and not entry.infoReceived then
			entry.infoReceived = { success = success == true, after = GetTime() - started }
		end
	end)
	for _, id in ipairs(UNSEEN) do
		byId[id].request = Capture("C_Item.RequestLoadItemDataByID", id)
	end
	C_Timer.After(WAIT, function()
		local ok, err = pcall(Finish)
		if not ok then
			running = false
			ns.Print("probe 4 failed: " .. tostring(err))
		end
	end)
end

ns.commands.probe4 = function()
	if running then
		ns.Print("probe 4 is already running")
		return
	end
	running = true
	ns.Print("probe 4: recording your worn and gear set items, and loading a few unseen ones. About 15 seconds.")
	local ok, err = pcall(Run)
	if not ok then
		running = false
		ns.Print("probe 4 failed: " .. tostring(err))
	end
end
