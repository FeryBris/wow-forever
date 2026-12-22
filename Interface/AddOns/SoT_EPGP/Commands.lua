-- /sot epgp: TabHelp.lua says what each does.

local _, ns = ...
local L = _G.SoT.L

local function officerOnly()
	if ns.IsOfficer() then
		return true
	end
	ns.Print(L("officers only."))
	return false
end

local function show(name)
	name = ns.CanonicalName(name)
	if not name then
		return
	end
	local main = ns.MainOf(name)
	if main ~= name then
		ns.Print(L("%s is an alt of %s - their standing:"), name, main)
		name = main
	end
	local s = ns.Ledger:StandingOf(name)
	ns.Print("%s: EP %d, GP %d, PR %.2f", name, s.ep, s.gp, s.pr)
	local alts = ns.AltsOf(name)
	if #alts > 0 then
		print(L("  alts: ") .. table.concat(alts, ", "))
	end
	for _, row in ipairs(ns.Ledger:Recent(name, 10, true)) do
		print(string.format("  %s  %+d EP %+d GP  %s%s  |cff888888%s|r", date("%m-%d %H:%M", row.t), row.ep, row.gp,
			row.link or row.reason or row.kind, row.char and (" (" .. row.char .. ")") or "", row.id))
	end
end

local function splitAmount(rest)
	local amount, tail = rest:match("^(%-?%d+)%s*(.-)$")
	return tonumber(amount), tail
end

-- /sot [raids|loot|epgp...] (SoT's command): the SoT window, on the last tab
-- used by default. False for a word that isn't a tab: SoT prints its help.
SoT.OpenWindow = function(tab)
	if not tab then
		ns.Window:Toggle()
		return true
	end
	if ns.Tabs[tab] then
		ns.Window:Toggle(tab)
		return true
	end
	return false
end

SoT.commands.epgp = function(input)
	local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	command = command:lower()

	if command == "" then
		ns.Window:Toggle("epgp")
	elseif command == "me" then
		show(ns.PlayerName())
	elseif command == "sync" then
		ns.Sync:Query()
		ns.Print(L("asked the officers for rows."))
	elseif command == "boss" then
		if not officerOnly() then
			return
		end
		local kill = ns.LootCouncil.lastKill
		if not kill then
			ns.Print(L("no boss kill seen since login."))
			return
		end
		ns.LootCouncil:AwardBoss(kill.encounterID, kill.name, kill.difficulty)
	elseif command == "raidep" then
		if not officerOnly() then
			return
		end
		local amount, reason = splitAmount(rest)
		if not amount or not IsInRaid() then
			ns.Print(L("/sot epgp raidep <amount> [reason], in a raid."))
			return
		end
		reason = reason ~= "" and reason or "Raid EP"
		local members, inGroup = ns.LootCouncil:RaidMembers()
		for _, name in ipairs(ns.LootCouncil:Bench(inGroup)) do
			members[#members + 1] = name
		end
		local added = ns.Ledger:AwardEP(members, amount, "ep", ns.Ledger:NewId("ep"), { reason = reason })
		ns.Announce("action", "%d EP to %d players (%s).", amount, #added, reason)
	elseif command == "ep" or command == "gp" then
		if not officerOnly() then
			return
		end
		local amount, name = splitAmount(rest)
		name = ns.CanonicalName(name or "")
		if not amount or not name then
			ns.Print(L("/sot epgp %s <amount> <First Last>"), command)
			return
		end
		local row = ns.Ledger:Adjust(name, command == "ep" and amount or 0, command == "gp" and amount or 0, "Manual")
		ns.Announce("action", "%s: %+d %s.", row.name, amount, command:upper())
	elseif command == "undo" then
		if not officerOnly() then
			return
		end
		local row, err = ns.Ledger:Undo(rest)
		if row then
			ns.Announce("undo", "undone: %s %+d EP %+d GP (%s).", row.name, row.ep, row.gp, tostring(row.reason))
		else
			ns.Print("%s", err)
		end
	elseif command == "bossep" then
		if not officerOnly() then
			return
		end
		local amount, boss = splitAmount(rest)
		if not amount or boss == "" then
			ns.Print(L("/sot epgp bossep <amount> <boss name>"))
			return
		end
		ns.Pricing:SetBossEP(boss, amount)
		ns.Print(L("%s gives %d EP."), boss, amount)
	elseif command == "price" then
		if not officerOnly() then
			return
		end
		local clear = rest:match("^clear%s+(.+)$")
		if clear then
			local itemID = ns.ItemIdFromLink(clear) or tonumber(clear)
			if itemID then
				ns.Pricing:ClearItemGP(itemID)
				ns.Print(L("%s uses the formula again."), clear)
			else
				ns.Print(L("/sot epgp price clear <item link>"))
			end
			return
		end
		local amount, link = splitAmount(rest)
		local itemID = ns.ItemIdFromLink(link) or tonumber(link)
		if not amount or not itemID then
			ns.Print(L("/sot epgp price <amount> <item link>"))
			return
		end
		ns.Pricing:SetItemGP(itemID, amount)
		ns.Print(L("%s costs %d GP."), link, amount)
	elseif command == "alts" then
		local list = {}
		for alt, link in pairs(ns.db.alts) do
			if link.main then
				list[#list + 1] = alt .. " -> " .. link.main
			end
		end
		table.sort(list)
		ns.Print(#list > 0 and (L("alts: ") .. table.concat(list, ", ")) or L("no alts linked."))
	elseif command == "alt" then
		if not officerOnly() then
			return
		end
		local alt, main = rest:match("^(.-)%s+to%s+(.+)$")
		local removing = false
		if not alt then
			alt = rest:match("^(.-)%s+%-$")
			removing = alt ~= nil
		end
		if not alt or alt == "" then
			ns.Print(L("/sot epgp alt <Alt Name> to <Main Name>, or /sot epgp alt <Alt Name> -"))
			return
		end
		local link, err = ns.Ledger:SetAlt(alt, not removing and main or nil)
		if not link then
			ns.Print("%s", err)
		elseif link.main then
			ns.Announce("action", "%s is an alt of %s: EP and GP go to %s from now on.", ns.CanonicalName(alt), link.main, link.main)
		else
			ns.Announce("action", "%s is no longer anyone's alt.", ns.CanonicalName(alt))
		end
	elseif command == "decay" then
		if not officerOnly() then
			return
		end
		local pct = ns.Settings().decayPct
		local done = ns.Ledger:DecayThisWeek()
		if done and rest ~= "force" then
			ns.Print(L("%s already decayed this week (%s, %d players). Again on purpose: /sot epgp decay force"),
				tostring(done.by or "?"), SoT.Date("%a %H:%M", done.t), done.rows)
			return
		end
		if rest ~= "confirm" and rest ~= "force" then
			ns.Print(L("this takes %d %% of everyone's EP and GP. /sot epgp decay confirm"), pct)
			return
		end
		local rows = ns.Ledger:Decay(pct, rest == "force")
		ns.Announce("action", "%d %% decay: %d players.", pct, #rows)
	else
		local name = (command .. " " .. rest):gsub("%s+$", "")
		if ns.Ledger:Standings()[ns.MainOf(name)] then
			show(name)
		else
			ns.Print(L("no player or command: %s. /sot help"), name)
		end
	end
end

-- In Czech, our font in our own dialogs (they are shared with other addons).
for name, dialog in pairs(StaticPopupDialogs) do
	if type(name) == "string" and name:find("^SOTEPGP_") then
		local onShow = dialog.OnShow
		dialog.OnShow = function(self, ...)
			SoT.PopupFonts(self)
			if onShow then
				onShow(self, ...)
			end
		end
		dialog.OnHide = SoT.PopupFontsBack
	end
end
