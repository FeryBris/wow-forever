-- Inspect: the gear of guild members near you, for the website, so it also
-- knows the gear of members who don't run SoT themselves. Here, not in SoT,
-- so only the guild master reads it (owner, 2026-12-19). The way MRT
-- does it (MRT\Inspect.lua): one NotifyInspect at a time, out of combat and
-- in range, then GetInventoryItemLink(unit, slot) after INSPECT_READY.
--
-- Saved in SoTDB.chars.inspected (keyed by full name), and as JSON in
-- SoTDB.chars.inspectedJson at logout for the Companion, which uploads it.
-- A member's gear is read again after a day. Characters of this account are
-- left out: their own export has more (gear sets, stats...).
-- An inspect another addon (MRT, the inspect window) asked for is read too.
--
-- /sot inspect - on / off and how many members are saved.

local SoT = _G.SoT
if SoT.commands.inspect then
	return -- SoT before 1.22.0 does it itself
end
local ns = SoT.chars

local EVERY = 4 -- seconds between two of our inspects
local AGAIN_AFTER = 24 * 60 * 60 -- a member's gear is read again after a day
local RETRY_AFTER = 120 -- a member whose inspect didn't answer, again after this
-- Item links arrive slot by slot after INSPECT_READY - in a 20-player raid
-- not all by 1.5 s (owner, 2026-12-14: most members saved with 5-13 slots).
-- Read a few times and keep the read with the most slots; no new inspect
-- of our own meanwhile, so the links stay this member's.
local READ_DELAYS = { 1.5, 3, 5 }
local READING_FOR = 5.5
-- Fewer slots than this (shirt and tabard not counted): the read is
-- partial and the member is inspected again soon, not after a day.
local FULL_SLOTS = 15
local PARTIAL_AGAIN_AFTER = 15 * 60
local KEEP_FOR = 30 * 24 * 60 * 60 -- entries older than this are dropped at logout

local function S(v)
	if ns.IsSecret(v) then
		return nil
	end
	return v
end

local function Enabled()
	return SoTDB.chars ~= nil and SoTDB.chars.inspectOff ~= true
end

local function Saved()
	SoTDB.chars.inspected = SoTDB.chars.inspected or {}
	return SoTDB.chars.inspected
end

local function UnitFullName(unit)
	local first, last = UnitName(unit)
	first, last = S(first), S(last)
	if type(first) ~= "string" or first == "" or first == UNKNOWNOBJECT then
		return nil
	end
	if type(last) == "string" and last ~= "" then
		return first .. " " .. last
	end
	return first
end

local function MyName()
	return UnitFullName("player")
end

-- A guild member other than this account's own characters.
local function IsOtherMember(unit)
	if not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then
		return false
	end
	local guild = S(GetGuildInfo(unit))
	if guild ~= ns.TARGET_GUILD then
		return false
	end
	local name = UnitFullName(unit)
	local own = SoTDB.chars.characters
	return name ~= nil and not (own and own[name])
end

local function Due(name)
	local entry = Saved()[name]
	if not entry or not entry.inspectedAt then
		return true
	end
	local age = time() - entry.inspectedAt
	if age > AGAIN_AFTER then
		return true
	end
	-- Partial: flagged, or (saved before the flag) counted from its slots.
	local worn = 0
	for _, item in ipairs(type(entry.items) == "table" and entry.items or {}) do
		if item.slot ~= 4 and item.slot ~= 19 then
			worn = worn + 1
		end
	end
	return worn < FULL_SLOTS and age > PARTIAL_AGAIN_AFTER
end

-- Units worth a look: the group, then target and mouseover (in town).
local function Candidates()
	local units = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			units[#units + 1] = "raid" .. i
		end
	elseif IsInGroup() then
		for i = 1, GetNumSubgroupMembers() do
			units[#units + 1] = "party" .. i
		end
	end
	units[#units + 1] = "target"
	units[#units + 1] = "mouseover"
	return units
end

local function InRange(unit)
	local ok, inRange = pcall(CheckInteractDistance, unit, 1)
	-- Unknown (the call refused) counts as in range; CanInspect decides.
	return not ok or inRange ~= false
end

local lastAsked = {} -- name -> GetTime() of our last NotifyInspect
local asked -- { name, guid } our own inspect, until INSPECT_READY
local readingUntil = 0 -- GetTime() until which an inspect is still being read
local bestRead = {} -- guid -> slots of the best read of the current inspect

local function Busy()
	return InCombatLockdown() or (InspectFrame and InspectFrame:IsShown()) or GetTime() < readingUntil
end

local function InspectNext()
	if not Enabled() or Busy() then
		return
	end
	local now = GetTime()
	for _, unit in ipairs(Candidates()) do
		if UnitExists(unit) and UnitIsConnected(unit) and IsOtherMember(unit) then
			local name = UnitFullName(unit)
			local guid = S(UnitGUID(unit))
			if name and guid and Due(name)
				and (not lastAsked[name] or now - lastAsked[name] > RETRY_AFTER)
				and InRange(unit) and CanInspect(unit, false)
			then
				lastAsked[name] = now
				asked = { name = name, guid = guid }
				NotifyInspect(unit)
				return
			end
		end
	end
end

-- The unit that is this GUID right now, if any.
local function UnitForGuid(guid)
	for _, unit in ipairs(Candidates()) do
		if UnitExists(unit) and S(UnitGUID(unit)) == guid then
			return unit
		end
	end
	return nil
end

-- The inspected player's spec and talents, in the shape of the wearer's own
-- export (Export.lua CollectTalents): GetInspectSpecialization and the
-- inspect trait config (Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID).
-- Whatever doesn't answer on Forever is left out (probe 5 measures it).
local function InspectTalents(unit)
	local talents = { active_group = 1 }
	local okSpec, specId = pcall(GetInspectSpecialization, unit)
	specId = okSpec and S(specId) or nil
	if type(specId) == "number" and specId > 0 then
		local _, specName, _, _, role = GetSpecializationInfoByID(specId)
		talents.specId, talents.first_tree, talents.role = specId, S(specName), S(role)
	end
	local configId = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or -1
	local info = C_Traits.GetConfigInfo(configId)
	local treeId = info and info.treeIDs and info.treeIDs[1]
	local selected = {}
	for _, nodeId in ipairs(treeId and C_Traits.GetTreeNodes(treeId) or {}) do
		local node = C_Traits.GetNodeInfo(configId, nodeId)
		if node and (node.ranksPurchased or 0) > 0 and node.activeEntry then
			local entry = C_Traits.GetEntryInfo(configId, node.activeEntry.entryID)
			local definition = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
			selected[#selected + 1] = {
				nodeId = nodeId,
				entryId = node.activeEntry.entryID,
				rank = node.activeEntry.rank,
				maxRanks = node.maxRanks,
				spellId = definition and definition.spellID or nil,
			}
		end
	end
	local okImport, importString = pcall(C_Traits.GenerateInspectImportString, unit)
	importString = okImport and S(importString) or nil
	if #selected > 0 or importString then
		talents.first_points = {
			format = "trait",
			configId = configId,
			treeId = treeId,
			importString = type(importString) == "string" and importString ~= "" and importString or nil,
			selected = selected,
		}
	end
	if not talents.specId and not talents.first_points then
		return nil
	end
	return talents
end

local function ReadGear(unit, guid)
	if S(UnitGUID(unit)) ~= guid or not IsOtherMember(unit) then
		return
	end
	local name = UnitFullName(unit)
	local items, sum, count, worn = {}, 0, 0, 0
	for slot = 1, 19 do
		local link = S(GetInventoryItemLink(unit, slot))
		local ok, item = pcall(function()
			return link and ns.ItemFromLink(link, slot)
		end)
		if ok and item then
			item.tooltip = nil -- the wearer's own export has it; keeps the file small
			items[#items + 1] = item
			if slot ~= 4 and slot ~= 19 and type(item.level) == "number" then
				sum, count = sum + item.level, count + 1
			end
			if slot ~= 4 and slot ~= 19 then
				worn = worn + 1
			end
		end
	end
	-- Nothing read (out of range by now, links not there): try again later.
	-- Fewer slots than an earlier read of this inspect: that one stays.
	if #items == 0 or #items < (bestRead[guid] or 0) then
		return
	end
	-- A fuller read of the same member from today stays too (a retry of a
	-- partial inspect that came back with less).
	local previous = Saved()[name]
	if previous and previous.inspectedAt and time() - previous.inspectedAt < AGAIN_AFTER
		and type(previous.items) == "table" and #previous.items > #items
	then
		return
	end
	bestRead[guid] = #items
	local _, classFile, classId = UnitClass(unit)
	local okTalents, talents = pcall(InspectTalents, unit)
	Saved()[name] = {
		talents = okTalents and talents or nil,
		name = name,
		guid = guid,
		class = S(classFile),
		classId = S(classId),
		level = S(UnitLevel(unit)),
		items = items,
		averageItemLevel = count > 0 and math.floor(sum / count * 100 + 0.5) / 100 or nil,
		inspectedAt = time(),
		partial = worn < FULL_SLOTS or nil,
		by = MyName(),
		realm = GetRealmName(),
	}
end

ns.On("INSPECT_READY", function(_, guid)
	guid = S(guid)
	if not guid or not Enabled() or InCombatLockdown() then
		return
	end
	local ours = asked and asked.guid == guid
	if ours then
		asked = nil
	end
	local unit = UnitForGuid(guid)
	if not unit or not IsOtherMember(unit) then
		return
	end
	-- Someone else's inspect (MRT, the inspect window) is read too, but
	-- not more than once a day either.
	if not ours and not Due(UnitFullName(unit)) then
		return
	end
	bestRead[guid] = 0
	readingUntil = GetTime() + READING_FOR
	for _, delay in ipairs(READ_DELAYS) do
		C_Timer.After(delay, function()
			if InCombatLockdown() then
				return
			end
			local now = UnitForGuid(guid)
			if now then
				pcall(ReadGear, now, guid)
			end
		end)
	end
end)

C_Timer.NewTicker(EVERY, function()
	local ok, err = pcall(InspectNext)
	if not ok then
		asked = nil
		ns.Print("inspect failed: " .. tostring(err))
	end
end)

-- The Companion's JSON, written with the file; old entries are dropped.
ns.On("PLAYER_LOGOUT", function()
	local saved = SoTDB.chars and SoTDB.chars.inspected
	if not saved then
		return
	end
	for name, entry in pairs(saved) do
		if not entry.inspectedAt or time() - entry.inspectedAt > KEEP_FOR then
			saved[name] = nil
		end
	end
	local ok, json = pcall(ns.EncodeJSON, saved)
	if ok then
		SoTDB.chars.inspectedJson = json
	end
end)

-- A checkbox in the council window's Settings tab (SoT_EPGP\TabSettings.lua);
-- without SoT_EPGP it's only /sot inspect on | off.
SoT.councilOptions = SoT.councilOptions or {}
table.insert(SoT.councilOptions, {
	label = "Read the gear of guild members near you",
	hint = "For the website, so it also knows the gear of members without SoT. Never in combat. Only for you. /sot inspect",
	get = Enabled,
	set = function(on)
		SoTDB.chars = SoTDB.chars or {}
		SoTDB.chars.inspectOff = not on
	end,
})

SoT.commands.inspect = function(rest)
	rest = (rest or ""):lower()
	if rest == "on" or rest == "off" then
		SoTDB.chars.inspectOff = rest == "off"
	end
	local count = 0
	for _ in pairs(SoTDB.chars.inspected or {}) do
		count = count + 1
	end
	ns.Print(("inspecting guild members is %s; gear of %d saved (/sot inspect on | off)."):format(
		Enabled() and "on" or "off", count))
end
