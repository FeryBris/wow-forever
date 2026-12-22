-- Awards given while RCLootCouncil had its own default responses get the
-- guild's (owner, 2026-12-22). Safe to repeat: a fixed award has the new
-- numbers, so it isn't fixed twice.
--
--   RCLootCouncil's defaults        the guild's (website: LootResponseSeeder)
--   1 Mainspec/Need             ->  1 BIS/Need, when the item is on the
--                                     winner's guild BiS list, else
--                                   2 Mainspec/Need
--   2 Offspec/Greed             ->  4 Offspec/Greed
--   3 Minor Upgrade             ->  3 Small Upgrade but not BiS
--
-- The winner's list: their guild list from SoT_WebData.bisNeeds (council
-- data), the item's lists from SoT_WebData.bis.
--   * RCLootCouncil's history: on every officer's computer, each its own copy.
--   * GP: the guild master's computer only - the ledger is shared, so one
--     writer. The award's rows are undone and one new row is written at the
--     new response's % (Offspec 50 %: half back). The other officers get the
--     rows by sync; the website takes the response from the new row
--     (EpgpImport).

local _, ns = ...
local L = _G.SoT.L

local LootFix = {}
ns.LootFix = LootFix

local GUILD = {
	{ id = 1, text = "BIS/Need", color = { 1, 0.94, 0, 1 } },
	{ id = 2, text = "Mainspec/Need", color = { 0, 1, 0, 1 } },
	{ id = 3, text = "Small Upgrade but not BiS", color = { 1, 0.5, 0, 1 } },
	{ id = 4, text = "Offspec/Greed", color = { 0, 0.7, 0.7, 1 } },
}

local DEFAULTS = { ["Mainspec/Need"] = 1, ["Offspec/Greed"] = 2, ["Minor Upgrade"] = 3 }

-- A response of RCLootCouncil's defaults. Ledger rows written before
-- 1.11.0 have no number: every one of them is.
function LootFix:IsOld(text, id)
	local old = DEFAULTS[text or ""]
	return old ~= nil and (id == nil or tonumber(id) == old)
end

local function data()
	local d = SoT_WebData
	if type(d) == "table" and type(d.bis) == "table" and next(d.bis)
		and type(d.bisNeeds) == "table" and next(d.bisNeeds) then
		return d
	end
end

-- name -> { class, spec }: the guild list each raider is on.
local function lists(d)
	local out = {}
	for _, people in pairs(d.bisNeeds) do
		if type(people) == "table" then
			for _, person in ipairs(people) do
				if type(person) == "table" and person.name then
					out[person.name] = { class = person.class, spec = person.spec }
				end
			end
		end
	end
	return out
end

local function upper(s)
	return type(s) == "string" and s:upper():gsub("%s", "") or nil
end

-- Is the item on the winner's guild list? Without a known list: on one of
-- their class's.
function LootFix:IsBis(d, people, name, class, itemID)
	local on = itemID and d.bis[itemID]
	if type(on) ~= "table" then
		return false
	end
	local list = people[name]
	class = upper(class) or (list and upper(list.class))
	if not class then
		return false
	end
	for _, entry in ipairs(on) do
		if type(entry) == "table" and upper(entry.class) == class and (not list or entry.spec == list.spec) then
			return true
		end
	end
	return false
end

-- Pricing: is the item on the winner's own guild list? Only a raider whose
-- list is known, so a guess never charges more.
local cache = { d = nil, people = nil }
function LootFix:OnGuildList(name, class, itemID)
	local d = data()
	if not d or not name then
		return false
	end
	if cache.d ~= d then
		cache.d, cache.people = d, lists(d)
	end
	return cache.people[name] ~= nil and self:IsBis(d, cache.people, name, class, itemID)
end

function LootFix:Target(d, people, text, name, class, itemID)
	if text == "Mainspec/Need" then
		return self:IsBis(d, people, name, class, itemID) and GUILD[1] or GUILD[2]
	elseif text == "Offspec/Greed" then
		return GUILD[4]
	end
	return GUILD[3]
end

local function classOf(name)
	local member = ns.GuildRoster()[name]
	return member and member.classFile
end

-- RCLootCouncil's history on this computer. Returns how many changed.
function LootFix:FixHistory(d, people)
	local db = RCLootCouncilLootDB
	if type(db) ~= "table" or type(db.factionrealm) ~= "table" then
		return 0
	end
	local fixed = 0
	for _, players in pairs(db.factionrealm) do
		if type(players) == "table" then
			for name, entries in pairs(players) do
				if type(entries) == "table" then
					for _, entry in ipairs(entries) do
						if type(entry) == "table" and not entry.isAwardReason and self:IsOld(entry.response, entry.responseID) then
							local winner = ns.CanonicalName(name)
							local r = self:Target(d, people, entry.response, winner, entry.class or classOf(winner),
								ns.ItemIdFromLink(entry.lootWon))
							entry.response = r.text
							entry.responseID = r.id
							entry.color = { r.color[1], r.color[2], r.color[3], r.color[4] }
							entry.typeCode = "default"
							fixed = fixed + 1
						end
					end
				end
			end
		end
	end
	return fixed
end

-- The ledger's awards whose newest row still has an old response, with the
-- award id (loot:<award>:<name>...).
local function oldAwards()
	local awards = {}
	for id, row in pairs(ns.db.entries) do
		local hid = row.kind == "loot" and id:match("^loot:([^:]+):")
		if hid then
			awards[hid] = true
		end
	end
	local list = {}
	for hid in pairs(awards) do
		local rows = ns.LootEdit:ActiveRows(hid)
		local last = rows[#rows]
		if last and LootFix:IsOld(last.response, last.responseID) then
			local gp = 0
			for _, row in ipairs(rows) do
				gp = gp + row.gp
			end
			list[#list + 1] = { hid = hid, last = last, gp = gp }
		end
	end
	table.sort(list, function(a, b)
		return a.hid < b.hid
	end)
	return list
end

-- GP: the guild master only. Returns awards fixed, GP given back.
function LootFix:FixGP(d, people)
	if not ns.IsGuildMaster() then
		return 0, 0
	end
	local fixed, back = 0, 0
	for _, award in ipairs(oldAwards()) do
		local last = award.last
		local winner = last.char or last.name
		local entry = ns.LootEdit:FindRC(award.hid)
		local r = self:Target(d, people, last.response, winner, (entry and entry.class) or classOf(winner), last.itemID)
		local oldPct = ns.Pricing:ResponsePct(DEFAULTS[last.response])
		local newPct = ns.Pricing:ResponsePct(r.id)
		local gp = oldPct > 0 and math.floor(award.gp * newPct / oldPct + 0.5) or award.gp
		if not entry and SoTRaid_UpdateAward then
			SoTRaid_UpdateAward(award.hid, { response = r.text, responseId = r.id })
		end
		ns.LootEdit:Recharge({
			source = entry and "rc" or "manual",
			hid = award.hid,
			winner = winner,
			link = last.link,
			boss = last.boss,
			response = r.text,
			responseID = r.id,
			gp = gp,
		})
		fixed = fixed + 1
		back = back + award.gp - gp
	end
	return fixed, back
end

function LootFix:Run()
	local d = data()
	if not d or not ns.db then
		return
	end
	local people = lists(d)
	local history = self:FixHistory(d, people)
	local awards, back = self:FixGP(d, people)
	if history + awards == 0 then
		return
	end
	ns.LootEdit:Done()
	if awards > 0 then
		ns.Announce("action", "loot responses fixed to the guild's (BiS lists): %d awards, %d GP given back.", awards, back)
	end
	if history > 0 then
		ns.Print(L("RCLootCouncil's history: %d awards now have the guild's responses."), history)
	end
end

-- One pass (guild master, 2026-12-22): BIS/Need to 150 %, then reprice the
-- awards the new rules change: weapons (x1.25), BIS/Need and items on the
-- winner's guild list. Awards given by hand keep their typed GP.
local REPRICE = "2026-12-22"
local repriceTries = 0

function LootFix:Reprice()
	if ns.db.repriced == REPRICE or not ns.IsGuildMaster() or not data() then
		return
	end
	local settings = ns.Settings()
	if settings.responses["1"] ~= 150 then
		settings.responses["1"] = 150
		settings.t = GetServerTime()
		ns.Sync:SendSettings()
	end
	local awards = {}
	for id, row in pairs(ns.db.entries) do
		local hid = row.kind == "loot" and id:match("^loot:([^:]+):")
		if hid and not hid:match("^m") then
			awards[hid] = true
		end
	end
	local todo, missing = {}, 0
	for hid in pairs(awards) do
		local rows = ns.LootEdit:ActiveRows(hid)
		local last = rows[#rows]
		local itemGP = last and last.link and ns.Pricing:ItemGP(last.link)
		-- Not cached yet: GetItemInfo asks the server, the next try prices
		-- it. Cached without a price (a token: no slot): keeps its GP.
		if last and last.link and not itemGP and not C_Item.GetItemInfo(last.link) then
			missing = missing + 1
		end
		if itemGP then
			local gp = 0
			for _, row in ipairs(rows) do
				gp = gp + row.gp
			end
			local winner = last.char or last.name
			local entry = ns.LootEdit:FindRC(hid)
			local class = (entry and entry.class) or classOf(winner)
			local equipLoc = select(4, C_Item.GetItemInfoInstant(last.link))
			local itemID = last.itemID or ns.ItemIdFromLink(last.link)
			if ns.Pricing.WEAPONS[equipLoc or ""] or tonumber(last.responseID) == ns.Pricing.BIS_RESPONSE
				or self:OnGuildList(winner, class, itemID) then
				local pct = ns.Pricing:AwardPct(last.responseID, false, winner, itemID, class)
				local newGP = math.floor(itemGP * pct / 100 + 0.5)
				if gp > 0 and newGP ~= gp then
					todo[#todo + 1] = { hid = hid, last = last, winner = winner, rc = entry ~= nil, gp = gp, newGP = newGP }
				end
			end
		end
	end
	if missing > 0 and repriceTries < 30 then
		repriceTries = repriceTries + 1
		C_Timer.After(5, function()
			LootFix:Reprice()
		end)
		return
	end
	table.sort(todo, function(a, b)
		return a.hid < b.hid
	end)
	local delta = 0
	for _, t in ipairs(todo) do
		ns.LootEdit:Recharge({
			source = t.rc and "rc" or "manual",
			hid = t.hid,
			winner = t.winner,
			link = t.last.link,
			boss = t.last.boss,
			response = t.last.response,
			responseID = t.last.responseID,
			gp = t.newGP,
		})
		delta = delta + t.newGP - t.gp
	end
	ns.db.repriced = REPRICE
	ns.LootEdit:Done()
	ns.Changed()
	ns.Announce("action", "GP repriced (weapons x1.25, BiS 150%%): %d awards, %+d GP.", #todo, delta)
end

-- After login, and again once the other officers' rows had time to come.
function LootFix:Init()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_LOGIN")
	frame:SetScript("OnEvent", function()
		frame:UnregisterEvent("PLAYER_LOGIN")
		for _, delay in ipairs({ 20, 180 }) do
			C_Timer.After(delay, function()
				LootFix:Run()
				LootFix:Reprice()
			end)
		end
	end)
end
