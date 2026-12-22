-- Changing an award afterwards (the Loot tab's right-click menu):
--   * RCLootCouncil's awards are changed in its own history - the
--     RCLootCouncilLootDB tables RCLootCouncil itself uses (AceDB hands out
--     the saved tables), so its history window shows the change and the
--     game saves it at logout / reload. Only on this computer: RCLootCouncil
--     doesn't send history edits (its own right-click edits are local too).
--   * Awards by hand live in the ledger (and SoTRaid's raid, for the website).
-- GP follows: the award's charges are undone and one new row is written
-- (ledger rows are never changed). SoTRaid's stored raids are re-exported.
--
-- RCLootCouncil's own history window edits (RCHistory_NameEdit /
-- RCHistory_ResponseEdit, lootHistory.lua CreateRightClickMenu) move the GP
-- the same way, and deleting an entry there gives its GP back (owner,
-- 2026-12-22) - RCLootCouncil sends nothing for that, see LootEdit:Init.

local _, ns = ...

local LootEdit = {}
ns.LootEdit = LootEdit

local events = LibStub("AceEvent-3.0"):Embed({})
local counter = 0

local function rc()
	return LibStub("AceAddon-3.0"):GetAddon("RCLootCouncil", true)
end

local function escape(s)
	return (s:gsub("%p", "%%%0"))
end

-- RCLootCouncil's responses (buttons), then its award reasons (Disenchant,
-- Banking...: no GP). { id, text, color = { r, g, b }, isAwardReason }
function LootEdit:Responses(withReasons)
	local list = {}
	local addon = rc()
	if addon then
		local ok, n = pcall(addon.GetNumButtons, addon, "default")
		for i = 1, (ok and tonumber(n)) or 0 do
			local okResponse, response = pcall(addon.GetResponse, addon, "default", i)
			if okResponse and type(response) == "table" and response.text then
				list[#list + 1] = { id = i, text = response.text, color = response.color }
			end
		end
		local okDb, db = pcall(addon.Getdb, addon)
		if withReasons and okDb and type(db) == "table" and type(db.awardReasons) == "table" then
			for i = 1, tonumber(db.numAwardReasons) or #db.awardReasons do
				local reason = db.awardReasons[i]
				if type(reason) == "table" and reason.text then
					list[#list + 1] = { id = i, text = reason.text, color = reason.color, isAwardReason = true }
				end
			end
		end
	end
	if #list == 0 then
		list[1] = { id = 1, text = "Awarded" }
	end
	return list
end

-- The award's loot rows that aren't undone, oldest first.
function LootEdit:ActiveRows(hid)
	local undone = {}
	for _, row in pairs(ns.db.entries) do
		if row.kind == "undo" and row.ref then
			undone[row.ref] = true
		end
	end
	local prefix = "^loot:" .. escape(hid) .. ":"
	local rows = {}
	for id, row in pairs(ns.db.entries) do
		if row.kind == "loot" and not undone[id] and id:find(prefix) then
			rows[#rows + 1] = row
		end
	end
	table.sort(rows, function(a, b)
		if a.t ~= b.t then
			return a.t < b.t
		end
		return a.id < b.id
	end)
	return rows
end

-- RCLootCouncil's history entry: entry, its realm's players table, name, index.
function LootEdit:FindRC(hid)
	local db = RCLootCouncilLootDB
	if type(db) ~= "table" or type(db.factionrealm) ~= "table" then
		return nil
	end
	for _, players in pairs(db.factionrealm) do
		if type(players) == "table" then
			for name, entries in pairs(players) do
				if type(entries) == "table" then
					for i, entry in ipairs(entries) do
						if entry.id == hid then
							return entry, players, name, i
						end
					end
				end
			end
		end
	end
	return nil
end

-- The award as it is now: { source = "rc" | "manual", hid, link, winner,
-- response, responseID, isAwardReason, boss, gp }.
function LootEdit:Get(hid)
	local rows = self:ActiveRows(hid)
	local gp = 0
	for _, row in ipairs(rows) do
		gp = gp + row.gp
	end
	local entry, _, name = self:FindRC(hid)
	if entry then
		return {
			source = "rc", hid = hid, link = entry.lootWon, winner = ns.CanonicalName(name),
			response = entry.response, responseID = entry.responseID, isAwardReason = entry.isAwardReason,
			boss = entry.boss, gp = gp,
		}
	end
	local last = rows[#rows]
	if last then
		return {
			source = "manual", hid = hid, link = last.link, winner = last.name, response = last.response,
			responseID = last.responseID, boss = last.boss, gp = gp,
		}
	end
	return nil
end

-- Undoes the award's charges and writes one row for how it is now. An award
-- by hand always keeps a row (the row is the award); RCLootCouncil's only
-- when it costs GP.
function LootEdit:Recharge(award)
	for _, row in ipairs(self:ActiveRows(award.hid)) do
		ns.Ledger:Undo(row.id)
	end
	if award.removed or (award.gp <= 0 and award.source ~= "manual") then
		return
	end
	counter = counter + 1
	ns.Ledger:Adjust(award.winner, 0, award.gp, award.response, {
		id = string.format("loot:%s:%s:e%d-%d", award.hid, award.winner, GetServerTime(), counter),
		kind = "loot",
		itemID = ns.ItemIdFromLink(award.link),
		link = award.link,
		boss = award.boss,
		response = award.response,
		responseID = award.responseID,
	})
end

-- RCLootCouncil's history window and SoTRaid's exports follow.
function LootEdit:Done()
	local addon = rc()
	local history = addon and addon:GetModule("RCLootHistory", true)
	if history and history:IsEnabled() and history.BuildData then
		pcall(history.BuildData, history)
	end
	if SoTRaid_Reexport then
		SoTRaid_Reexport()
	end
	ns.Window:Refresh()
end

local function classOf(name)
	local member = ns.GuildRoster()[name]
	return member and member.classFile
end

function LootEdit:Remove(hid)
	local award = self:Get(hid)
	if not award then
		return
	end
	if award.source == "rc" then
		local _, players, name, i = self:FindRC(hid)
		table.remove(players[name], i)
		if #players[name] == 0 then
			players[name] = nil
		end
	elseif SoTRaid_UpdateAward then
		SoTRaid_UpdateAward(hid, { removed = true })
	end
	award.removed = true
	self:Recharge(award)
	ns.Announce("undo", "removed %s (%s), GP given back.", tostring(award.link), award.winner)
	self:Done()
end

function LootEdit:SetWinner(hid, winner)
	local award = self:Get(hid)
	winner = ns.CanonicalName((winner or ""):match("^%s*(.-)%s*$"))
	if not award or not winner or winner == award.winner then
		return
	end
	if award.source == "rc" then
		local entry, players, name, i = self:FindRC(hid)
		table.remove(players[name], i)
		if #players[name] == 0 then
			players[name] = nil
		end
		players[winner] = players[winner] or {}
		table.insert(players[winner], entry)
		entry.class = classOf(winner) or entry.class
	elseif SoTRaid_UpdateAward then
		SoTRaid_UpdateAward(hid, { winner = winner })
	end
	award.winner = winner
	self:Recharge(award)
	ns.Announce("action", "%s now goes to %s (%d GP).", tostring(award.link), winner, award.gp)
	self:Done()
end

-- GP for a response: the item's price x the response's %.
local function responseGP(award, response)
	local itemGP = ns.Pricing:ItemGP(award.link)
	if not itemGP then
		return award.gp
	end
	local pct = ns.Pricing:AwardPct(response.id, response.isAwardReason, award.winner, ns.ItemIdFromLink(award.link))
	return math.floor(itemGP * pct / 100 + 0.5)
end

function LootEdit:SetResponse(hid, response)
	local award = self:Get(hid)
	if not award then
		return
	end
	if award.source == "rc" then
		local entry = self:FindRC(hid)
		entry.response = response.text
		local c = response.color
		entry.color = type(c) == "table" and { c[1], c[2], c[3], c[4] or 1 } or entry.color
		entry.responseID = response.id
		entry.isAwardReason = response.isAwardReason or false
		entry.typeCode = "default"
	elseif SoTRaid_UpdateAward then
		SoTRaid_UpdateAward(hid, { response = response.text, responseId = not response.isAwardReason and response.id or nil })
	end
	award.response, award.responseID = response.text, response.id
	award.gp = responseGP(award, response)
	self:Recharge(award)
	ns.Announce("action", "%s (%s): %s, %d GP.", tostring(award.link), award.winner, response.text, award.gp)
	self:Done()
end

function LootEdit:SetBoss(hid, boss)
	local award = self:Get(hid)
	if not award then
		return
	end
	boss = (boss or ""):match("^%s*(.-)%s*$")
	if award.source == "rc" then
		-- GP doesn't change: only RCLootCouncil's entry.
		self:FindRC(hid).boss = boss ~= "" and boss or nil
	else
		if SoTRaid_UpdateAward then
			SoTRaid_UpdateAward(hid, { boss = boss })
		end
		award.boss = boss ~= "" and boss or nil
		self:Recharge(award)
	end
	self:Done()
end

function LootEdit:SetGP(hid, gp)
	local award = self:Get(hid)
	gp = tonumber(gp)
	if not award or not gp or gp < 0 then
		return
	end
	award.gp = math.floor(gp)
	self:Recharge(award)
	ns.Announce("action", "%s (%s): %d GP.", tostring(award.link), award.winner, award.gp)
	self:Done()
end

-- RCLootCouncil's history window: its row = { name, num } after the edit.
local function rcEntry(row)
	local addon = rc()
	local lootDB = addon and addon.lootDB and addon.lootDB.factionrealm
	local list = type(row) == "table" and lootDB and lootDB[row.name]
	return list and list[row.num]
end

-- An award gone from RCLootCouncil's history: its GP back. Undo rows have
-- fixed ids, so officers doing it at once write each one once.
function LootEdit:Refund(hid)
	if not hid or self:FindRC(hid) or not ns.IsOfficer() then
		return
	end
	local rows = self:ActiveRows(hid)
	if #rows == 0 then
		return
	end
	local gp = 0
	for _, row in ipairs(rows) do
		gp = gp + row.gp
		ns.Ledger:Undo(row.id)
	end
	local last = rows[#rows]
	ns.Announce("undo", "removed %s (%s), %d GP given back.", tostring(last.link), last.char or last.name, gp)
	self:Done()
end

-- RCLootCouncil sends no message when an entry is deleted: its history
-- window's delete button (LootHistory.SetCellDelete, double click: tremove)
-- is wrapped, and the delete the master looter sends to the council
-- (OnHistoryDeleteReceived) is hooked. Not its bulk deletes (a player's or
-- an instance's whole history, entries older than a date): those tidy up.
function LootEdit:Init()
	local addon = rc()
	local history = addon and addon:GetModule("RCLootHistory", true)
	if not history then
		return
	end
	hooksecurefunc(history, "OnHistoryDeleteReceived", function(_, id)
		LootEdit:Refund(id)
	end)
	local setCellDelete = history.SetCellDelete
	if type(setCellDelete) ~= "function" then
		return
	end
	-- BuildData puts the function into each row when the window fills.
	history.SetCellDelete = function(rowFrame, frame, data, cols, row, realrow, ...)
		setCellDelete(rowFrame, frame, data, cols, row, realrow, ...)
		local click = frame and frame:GetScript("OnClick")
		if not click then
			return
		end
		frame:SetScript("OnClick", function(...)
			local entry = type(data) == "table" and rcEntry(data[realrow])
			click(...)
			if entry and entry.id then
				LootEdit:Refund(entry.id)
			end
		end)
	end
end

events:RegisterMessage("RCHistory_NameEdit", function(_, row)
	local entry = rcEntry(row)
	if not entry or not ns.IsOfficer() then
		return
	end
	local award = LootEdit:Get(entry.id)
	if award and award.gp > 0 then
		LootEdit:Recharge(award) -- same GP, the new winner
		ns.Announce("action", "%d GP for %s moved to %s.", award.gp, tostring(award.link), award.winner)
	end
	if SoTRaid_Reexport then
		SoTRaid_Reexport()
	end
end)

events:RegisterMessage("RCHistory_ResponseEdit", function(_, row)
	local entry = rcEntry(row)
	if not entry or not ns.IsOfficer() then
		return
	end
	local award = LootEdit:Get(entry.id)
	if award then
		award.gp = responseGP(award, { id = entry.responseID, isAwardReason = entry.isAwardReason })
		LootEdit:Recharge(award)
		ns.Announce("action", "%s (%s): %s, %d GP.", tostring(award.link), award.winner, tostring(entry.response), award.gp)
	end
	if SoTRaid_Reexport then
		SoTRaid_Reexport()
	end
end)
