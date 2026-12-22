-- RCLootCouncil hooks:
--   * GP when the master looter awards an item: RCMLLootHistorySend (fires on
--     the ML with the history row; core.lua's message list). The row's id
--     makes ours, so an award is charged once.
--   * EP for a boss kill: ENCOUNTER_END (success), awarded by the master
--     looter or raid leader who is an officer. Two officers awarding the
--     same kill write the same ids, so it counts once. Only while
--     RCLootCouncil handles the loot: a raid where the master looter said
--     no to it is outside EPGP (owner, 2026-12-22).
--   * EP / GP / PR columns in the voting frame (VotingFrame/ColumnAPI.lua).

local _, ns = ...
local L = _G.SoT.L

local LootCouncil = {}
ns.LootCouncil = LootCouncil

local events = LibStub("AceEvent-3.0"):Embed({})

local function rc()
	return LibStub("AceAddon-3.0"):GetAddon("RCLootCouncil", true)
end

-- Everyone in the raid group, "First Last"; seen[name] = subgroup (or true).
function LootCouncil:RaidMembers()
	local names = {}
	local seen = {}
	for i = 1, GetNumGroupMembers() or 0 do
		local name = ns.UnitFullName("raid" .. i)
		-- GetRaidRosterInfo: name, rank, subgroup, ... (doc)
		local rosterName, _, subgroup = GetRaidRosterInfo(i)
		if not name and not ns.IsSecret(rosterName) then
			name = ns.ShortName(rosterName)
		end
		name = name and ns.CanonicalName(name)
		if name and not seen[name] then
			seen[name] = (not ns.IsSecret(subgroup) and subgroup) or true
			names[#names + 1] = name
		end
	end
	return names, seen
end

-- SoTRaid's bench groups (the settings), 7 and 8 without it.
function LootCouncil:IsBenchGroup(subgroup)
	local settings = SoTDB.raid and SoTDB.raid.settings
	for _, group in ipairs(settings and settings.benchGroups or { 7, 8 }) do
		if group == subgroup then
			return true
		end
	end
	return false
end

-- Who plays and who sits: the group minus the bench groups, and the bench
-- groups plus SoTRaid's bench list (people who left it stay benched).
function LootCouncil:Split()
	local members, seen = self:RaidMembers()
	local active, bench = {}, {}
	for _, name in ipairs(members) do
		if self:IsBenchGroup(seen[name]) then
			bench[#bench + 1] = name
		else
			active[#active + 1] = name
		end
	end
	for _, name in ipairs(self:Bench(seen)) do
		bench[#bench + 1] = name
	end
	return active, bench
end

-- The bench, from SoTRaid's raid (/sot raid bench add), without anyone in
-- the group.
function LootCouncil:Bench(inGroup)
	local names = {}
	local raid = SoTDB.raid and SoTDB.raid.current
	for name in pairs(raid and raid.bench or {}) do
		if not inGroup[name] then
			names[#names + 1] = name
		end
	end
	return names
end

-- RCLootCouncil's handleLoot: the master looter said yes to using it in
-- this raid (sent to the whole group, so the raid leader knows it too).
function LootCouncil:MayAutoAward()
	local addon = rc()
	if not (addon and addon.handleLoot) then
		return false
	end
	return ns.IsOfficer() and (addon.isMasterLooter or UnitIsGroupLeader("player"))
end

-- EP for a kill to the raid, and benchPct % of it to the bench.
-- members / bench / t: a kill in a raid by hand or a past one (the Raids
-- tab); without them the group as it is now.
function LootCouncil:AwardBoss(encounterID, bossName, difficulty, members, bench, t)
	local amount = ns.Pricing:BossEP(bossName)
	if not amount or amount <= 0 then
		return
	end
	if not members then
		members, bench = self:Split()
	end
	bench = bench or {}
	local prefix = string.format("boss:%s:%s", tostring(encounterID or bossName), date("%Y%m%d", t or GetServerTime()))
	local fields = { boss = bossName, encounterID = encounterID, difficulty = difficulty, reason = bossName }
	local added = ns.Ledger:AwardEP(members, amount, "boss", prefix, fields)
	local benchAmount = math.floor(amount * (ns.Settings().benchPct or 0) / 100)
	if benchAmount > 0 and #bench > 0 then
		fields.reason = bossName .. " (bench)"
		ns.Ledger:AwardEP(bench, benchAmount, "bench", prefix .. ":bench", fields)
	end
	if #added > 0 then
		ns.Announce("action", "%d EP for %s to %d players%s.", amount, tostring(bossName), #added,
			#bench > 0 and (" and " .. benchAmount .. " EP to " .. #bench .. " on the bench") or "")
	end
end

-- A kill's boss EP rows (the raid's and the bench's) that aren't undone:
-- ids "boss:<encounterID or boss>:<YYYYMMDD>:...".
function LootCouncil:BossRows(boss)
	local prefix = string.format("boss:%s:%s:", tostring(boss.encounterID or boss.name), date("%Y%m%d", boss.t))
	local undone, rows = {}, {}
	for _, row in pairs(ns.db.entries) do
		if row.kind == "undo" and row.ref then
			undone[row.ref] = true
		end
	end
	for id, row in pairs(ns.db.entries) do
		if id:sub(1, #prefix) == prefix and not undone[id] then
			rows[#rows + 1] = row
		end
	end
	return rows
end

-- ENCOUNTER_END: encounterID, encounterName, difficultyID, groupSize, success.
function LootCouncil:OnEncounterEnd(encounterID, encounterName, _, groupSize, success)
	if (success ~= 1 and success ~= true) or ns.IsSecret(encounterID, encounterName) then
		return
	end
	local _, instanceType, _, _, maxPlayers = GetInstanceInfo()
	if instanceType ~= "raid" or not IsInRaid() then
		return
	end
	self.lastKill = { encounterID = encounterID, name = encounterName, difficulty = (maxPlayers or groupSize) .. " Player" }
	if ns.Settings().autoBossEP and self:MayAutoAward() then
		self:AwardBoss(encounterID, encounterName, self.lastKill.difficulty)
	end
end

-- RCMLLootHistorySend(history, winner, responseID, boss, reason, session, candData)
function LootCouncil:OnHistory(history, winner, tries)
	if not ns.Settings().autoGP or not ns.IsOfficer() or type(history) ~= "table" or not history.lootWon then
		return
	end
	local link = history.lootWon
	local itemGP = ns.Pricing:ItemGP(link)
	if not itemGP then
		-- The client may not have the item cached yet.
		tries = (tries or 0) + 1
		if tries <= 5 then
			C_Timer.After(1, function()
				LootCouncil:OnHistory(history, winner, tries)
			end)
		else
			ns.Print(L("no GP for %s (no price, no slot). /sot epgp gp <amount> <First Last> charges it by hand."), link)
		end
		return
	end
	local name = ns.CanonicalName(winner)
	local pct = ns.Pricing:AwardPct(history.responseID, history.isAwardReason, name, ns.ItemIdFromLink(link), history.class)
	local gp = math.floor(itemGP * pct / 100 + 0.5)
	if gp <= 0 then
		return
	end
	local row = ns.Ledger:Adjust(name, 0, gp, history.response, {
		id = "loot:" .. tostring(history.id or ns.Ledger:NewId("loot")) .. ":" .. name,
		kind = "loot",
		itemID = ns.ItemIdFromLink(link),
		link = link,
		boss = history.boss,
		response = history.response,
		-- LootFix tells old rows by a missing number.
		responseID = not history.isAwardReason and tonumber(history.responseID) or nil,
	})
	if row then
		ns.Announce("loot", "%s: %d GP for %s (%s, %d %%).", name, gp, link, tostring(history.response), pct)
	end
end

-- Voting frame columns -------------------------------------------------

local function cell(field)
	return function(_, frame, data, _, _, realrow, column)
		local name = data[realrow].name
		local s = ns.Ledger:StandingOf(name)
		local value = s[field] or 0
		if field == "pr" then
			frame.text:SetText(string.format("%.2f", value))
		else
			frame.text:SetText(tostring(value))
		end
		data[realrow].cols[column].value = value
	end
end

local COLUMNS = {
	{ name = "EP", colName = "sotepgp_ep", width = 40, align = "CENTER", DoCellUpdate = cell("ep") },
	{ name = "GP", colName = "sotepgp_gp", width = 40, align = "CENTER", DoCellUpdate = cell("gp") },
	{ name = "PR", colName = "sotepgp_pr", width = 45, align = "CENTER", DoCellUpdate = cell("pr") },
}

function LootCouncil:AddColumns()
	local addon = rc()
	local voting = addon and addon:GetModule("RCVotingFrame", true)
	if not voting or self.columnsAdded then
		return
	end
	if not voting.scrollCols then
		hooksecurefunc(voting, "OnInitialize", function()
			LootCouncil:AddColumns()
		end)
		return
	end
	for _, spec in ipairs(COLUMNS) do
		if not voting:GetColumn(spec.colName) then
			voting:AddColumn(spec, "response", "after")
		end
	end
	self.columnsAdded = true
	ns.OnChange(function()
		if voting.frame and voting.frame:IsShown() and voting.Update then
			voting:Update()
		end
	end)
end

function LootCouncil:Init()
	events:RegisterMessage("RCMLLootHistorySend", function(_, history, winner)
		LootCouncil:OnHistory(history, winner)
	end)
	events:RegisterEvent("ENCOUNTER_END", function(_, ...)
		LootCouncil:OnEncounterEnd(...)
	end)
	self:AddColumns()
end
