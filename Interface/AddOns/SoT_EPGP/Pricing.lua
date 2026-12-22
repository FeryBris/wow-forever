-- GP of an item and EP of a boss.
--
-- GP = gpBase * 2^(itemLevel / 26 + quality - 4) * slot multiplier - the
-- classic EPGP formula. An item with its own price (itemValues: tokens,
-- quest items, anything the formula gets wrong) uses that instead.
-- C_Item.GetItemInfo / GetDetailedItemLevelInfo: measured by SoTCharacterSync.

local _, ns = ...

local Pricing = {}
ns.Pricing = Pricing

Pricing.SLOTS = {
	INVTYPE_HEAD = 1, INVTYPE_CHEST = 1, INVTYPE_ROBE = 1, INVTYPE_LEGS = 1,
	INVTYPE_SHOULDER = 0.75, INVTYPE_HAND = 0.75, INVTYPE_WAIST = 0.75, INVTYPE_FEET = 0.75, INVTYPE_TRINKET = 0.75,
	INVTYPE_NECK = 0.5, INVTYPE_WRIST = 0.5, INVTYPE_FINGER = 0.5, INVTYPE_CLOAK = 0.5,
	-- Every weapon the same, ranged ones too (owner, 2026-12-22; the classic
	-- formula had two-hand 2, one-hand 1.5, off-hand and ranged 0.5).
	INVTYPE_2HWEAPON = 1.25, INVTYPE_WEAPONMAINHAND = 1.25, INVTYPE_WEAPON = 1.25, INVTYPE_WEAPONOFFHAND = 1.25,
	INVTYPE_RANGED = 1.25, INVTYPE_RANGEDRIGHT = 1.25, INVTYPE_THROWN = 1.25,
	INVTYPE_SHIELD = 0.5, INVTYPE_HOLDABLE = 0.5, INVTYPE_RELIC = 0.5,
}

-- The formula's GP for an item link or ID; nil while the client hasn't
-- cached the item, or when it has no slot.
function Pricing:FormulaGP(item)
	local _, _, quality, itemLevel, _, _, _, _, equipLoc = C_Item.GetItemInfo(item)
	if not quality or not itemLevel then
		return nil
	end
	local detailed = C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(item)
	if detailed and detailed > 0 then
		itemLevel = detailed
	end
	local slot = self.SLOTS[equipLoc or ""]
	if not slot then
		return nil
	end
	return math.floor(ns.Settings().gpBase * 2 ^ (itemLevel / 26 + quality - 4) * slot + 0.5)
end

Pricing.WEAPONS = {
	INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true,
	INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true,
}

-- GP of an item link or ID, and how it was found ("price", "formula").
-- An officer's price wins (a removed one is { removed = true }).
function Pricing:ItemGP(item)
	local itemID = type(item) == "number" and item or ns.ItemIdFromLink(item)
	if not itemID then
		return nil
	end
	local own = ns.db.itemValues[tostring(itemID)]
	if own and not own.removed then
		return own.value, "price"
	end
	local gp = self:FormulaGP(item)
	return gp, gp and "formula" or nil
end

-- % of the item's GP a response pays. RCLootCouncil's history row: the
-- button number in responseID, or an award reason (isAwardReason).
function Pricing:ResponsePct(responseID, isAwardReason)
	if isAwardReason then
		return 0
	end
	local pct = ns.Settings().responses[tostring(responseID)]
	if pct then
		return pct
	end
	if tonumber(responseID) then
		return 100
	end
	return 0 -- PASS, AUTOPASS, BONUSROLL...: not a request for the item
end

-- BIS/Need's button.
Pricing.BIS_RESPONSE = 1

-- % an award pays: its response's, but an item on the winner's guild BiS
-- list pays at least BIS/Need's, whichever button was clicked (owner,
-- 2026-12-22). Award reasons and passes still pay nothing.
function Pricing:AwardPct(responseID, isAwardReason, winner, itemID, class)
	local pct = self:ResponsePct(responseID, isAwardReason)
	if pct <= 0 or not winner or not itemID then
		return pct
	end
	if ns.LootFix and ns.LootFix:OnGuildList(winner, class, itemID) then
		return math.max(pct, self:ResponsePct(self.BIS_RESPONSE))
	end
	return pct
end

function Pricing:BossEP(name)
	local own = name and ns.db.bossValues[name]
	if own then
		return own.value
	end
	return ns.Settings().bossEP
end

-- Officers set a boss's EP or an item's price; synced like rows (the newest
-- change wins, so a removal is a change too).
function Pricing:SetBossEP(name, value)
	local entry = { value = value, by = ns.PlayerName(), t = GetServerTime() }
	ns.db.bossValues[name] = entry
	ns.Sync:SendValue("boss", name, entry)
	ns.Changed()
end

function Pricing:SetItemGP(itemID, value)
	local key = tostring(itemID)
	local entry = { value = value, by = ns.PlayerName(), t = GetServerTime() }
	ns.db.itemValues[key] = entry
	ns.Sync:SendValue("item", key, entry)
	ns.Changed()
end

function Pricing:ClearItemGP(itemID)
	local key = tostring(itemID)
	local entry = { removed = true, by = ns.PlayerName(), t = GetServerTime() }
	ns.db.itemValues[key] = entry
	ns.Sync:SendValue("item", key, entry)
	ns.Changed()
end
