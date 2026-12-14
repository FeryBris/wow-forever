-- SoTCharacterSync probe 5: what an inspect tells about ANOTHER player's
-- talents and spec (web docs/TODO.md, "Gear of guild members by inspecting
-- them"): which of the inspect functions work on Forever, so SoT's inspect
-- (Characters\Inspect.lua) can save talents next to the gear.
--
--   Target a guild member (in range, out of combat), /sotchar probe5,
--   wait for "done" (a few seconds), then /reload.
--
-- After NotifyInspect + INSPECT_READY it records:
--   spec:     GetInspectSpecialization, GetSpecializationInfoByID
--   traits:   the inspect trait config (Constants.TraitConsts
--             .INSPECT_TRAIT_CONFIG_ID, -1 in the dump): GetConfigInfo, the
--             tree's selected nodes (as SoT's own CollectTalents), and
--             C_Traits.GenerateInspectImportString
--   classic:  GetNumTalentTabs / GetTalentTabInfo / GetTalentInfo with
--             isInspect = true, GetInspectTalent
--   other:    C_PaperDollInfo.GetInspectItemLevel, GetInspectGuildInfo,
--             RequestInspectHonorData -> INSPECT_HONOR_UPDATE ->
--             GetInspectHonorData, GetInspectArenaData
-- Every call goes through ns.Capture, so a missing or failing function is
-- recorded too. Your own talents are recorded next to it for comparison.
--
-- Saved to SoTDB.chars.probe5["Target Name"].

local ns = SoT.chars
local Capture, First = ns.Capture, ns.First

local UNIT = "target"
local READ_DELAY = 1 -- talents and items arrive a moment after INSPECT_READY

local running = false

local function UnitFullName(unit)
	local first, last = UnitName(unit)
	if ns.IsSecret(first) or not first then
		return nil
	end
	if last and last ~= "" and not ns.IsSecret(last) then
		return first .. " " .. last
	end
	return first
end

-- A trait config's selected nodes, as SoT's own CollectTalents reads them.
local function Traits(configId)
	local out = { configId = configId }
	out.configInfo = Capture("C_Traits.GetConfigInfo", configId)
	local info = First(out.configInfo)
	local treeId = type(info) == "table" and info.treeIDs and info.treeIDs[1] or nil
	out.treeId = treeId
	if not treeId then
		return out
	end
	local nodesRec = Capture("C_Traits.GetTreeNodes", treeId)
	local nodes = First(nodesRec)
	out.nodeCount = type(nodes) == "table" and #nodes or nil
	out.selected = {}
	out.firstNodeInfo = nil
	for _, nodeId in ipairs(type(nodes) == "table" and nodes or {}) do
		local ok, node = pcall(C_Traits.GetNodeInfo, configId, nodeId)
		if ok and type(node) == "table" then
			if not out.firstNodeInfo then
				out.firstNodeInfo = ns.Plain(node)
			end
			if (node.ranksPurchased or 0) > 0 and node.activeEntry then
				local entryOk, entry = pcall(C_Traits.GetEntryInfo, configId, node.activeEntry.entryID)
				local definition = entryOk and entry and entry.definitionID
					and C_Traits.GetDefinitionInfo(entry.definitionID) or nil
				out.selected[#out.selected + 1] = {
					nodeId = nodeId,
					entryId = node.activeEntry.entryID,
					rank = node.activeEntry.rank,
					maxRanks = node.maxRanks,
					spellId = definition and definition.spellID or nil,
				}
			end
		elseif not ok then
			out.nodeError = tostring(node)
			break
		end
	end
	return out
end

-- The classic talent functions with isInspect = true (tab 1, a few talents).
local function ClassicTalents()
	local out = {
		tabs = Capture("GetNumTalentTabs", true),
		tab1 = Capture("GetTalentTabInfo", 1, true),
		talents = {},
		inspectTalent = Capture("GetInspectTalent", 1),
	}
	for i = 1, 3 do
		out.talents[i] = Capture("GetTalentInfo", 1, i, true)
	end
	return out
end

local function Read(probe, done)
	local specRec = Capture("GetInspectSpecialization", UNIT)
	local specId = First(specRec)
	local inspectConfig = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
	probe.spec = {
		id = specRec,
		info = type(specId) == "number" and specId > 0 and Capture("GetSpecializationInfoByID", specId) or nil,
	}
	probe.inspectConfigId = inspectConfig
	probe.traits = Traits(inspectConfig or -1)
	probe.importString = Capture("C_Traits.GenerateInspectImportString", UNIT)
	probe.classic = ClassicTalents()
	probe.itemLevel = Capture("C_PaperDollInfo.GetInspectItemLevel", UNIT)
	probe.guild = Capture("GetInspectGuildInfo", UNIT)

	-- PvP needs its own request.
	probe.honorRequest = Capture("RequestInspectHonorData")
	ns.WaitFor("INSPECT_HONOR_UPDATE", 4, function(fired)
		probe.honorAnswered = fired
		probe.honor = Capture("GetInspectHonorData")
		probe.arena = Capture("GetInspectArenaData", 1)
		done()
	end, done)
end

local function Finish(probe)
	running = false
	SoTDB.chars.probe5 = SoTDB.chars.probe5 or {}
	SoTDB.chars.probe5[probe.meta.target] = probe
	local spec = probe.spec.info and probe.spec.info.values and probe.spec.info.values[2]
	local import = First(probe.importString)
	ns.Print(("done for %s: spec %s, %s selected inspect talents, import string %s, honor %s. now /reload to save."):format(
		probe.meta.target,
		tostring(spec or First(probe.spec.id)),
		tostring(probe.traits.selected and #probe.traits.selected or "no"),
		type(import) == "string" and (#import .. " chars") or "none",
		probe.honorAnswered and "answered" or "no answer"))
end

local function Run()
	if not UnitExists(UNIT) or not UnitIsPlayer(UNIT) or UnitIsUnit(UNIT, "player") then
		ns.Print("probe 5: target another player first (a guild member, in range).")
		return false
	end
	if InCombatLockdown() then
		ns.Print("probe 5: not in combat.")
		return false
	end
	local probe = {
		meta = {
			character = UnitFullName("player"),
			target = UnitFullName(UNIT) or "?",
			targetGuid = UnitGUID(UNIT),
			at = time(),
			build = { GetBuildInfo() },
			addonVersion = ns.VERSION,
		},
		canInspect = Capture("CanInspect", UNIT, false),
		inRange = Capture("CheckInteractDistance", UNIT, 1),
		ownSpec = Capture("C_SpecializationInfo.GetSpecialization"),
		ownConfigId = Capture("C_ClassTalents.GetActiveConfigID"),
	}
	probe.notify = Capture("NotifyInspect", UNIT)
	local started = GetTime()
	ns.WaitFor("INSPECT_READY", 5, function(fired, guid)
		probe.ready = { fired = fired, guid = guid, after = GetTime() - started }
		if not fired then
			Finish(probe)
			return
		end
		C_Timer.After(READ_DELAY, function()
			local ok, err = pcall(Read, probe, function()
				Finish(probe)
			end)
			if not ok then
				probe.error = tostring(err)
				Finish(probe)
			end
		end)
	end, function()
		running = false
	end)
	return true
end

ns.commands.probe5 = function()
	if running then
		ns.Print("probe 5 is already running")
		return
	end
	running = true
	local ok, started = pcall(Run)
	if not ok then
		running = false
		ns.Print("probe 5 failed: " .. tostring(started))
	elseif not started then
		running = false
	else
		ns.Print("probe 5: inspecting your target's talents. A few seconds.")
	end
end
