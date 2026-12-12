-- /sotepgp

local _, ns = ...

local function help()
	ns.Print("commands:")
	print("  /sot - the SoT window (last tab); /sot raids | loot | epgp | attendance | logs - that tab")
	print("  /sotepgp - the SoT window (EPGP tab); /sotepgp raids | loot - the other tabs")
	print("  /sotepgp me | <First Last> - EP, GP, PR and the last rows")
	print("  /sotepgp config - settings (officers)")
	print("  officers:")
	print("  /sotepgp boss - EP for the last boss kill (if nobody gave it)")
	print("  /sotepgp raidep <amount> [reason] - EP to the raid and bench")
	print("  /sotepgp ep <amount> <First Last> - EP to one player (negative takes)")
	print("  /sotepgp gp <amount> <First Last> - GP to one player")
	print("  /sotepgp undo <row id> - reverse a row")
	print("  /sotepgp bossep <amount> <boss name> - a boss's own EP")
	print("  /sotepgp price - the item prices tab")
	print("  /sotepgp price <amount> <item link> - an item's own GP (0 = free)")
	print("  /sotepgp price clear <item link> - back to the formula")
	print("  /sotepgp decay confirm - decay everyone by the decay %")
	print("  /sotepgp alt <Alt Name> to <Main Name> - the alt's EP / GP go to the main from now on")
	print("  /sotepgp alt <Alt Name> - - remove the link; /sotepgp alts - every link")
	print("  /sotepgp sync - ask officers for rows")
end

local function officerOnly()
	if ns.IsOfficer() then
		return true
	end
	ns.Print("officers only.")
	return false
end

local function show(name)
	name = ns.CanonicalName(name)
	if not name then
		return
	end
	local main = ns.MainOf(name)
	if main ~= name then
		ns.Print("%s is an alt of %s - their standing:", name, main)
		name = main
	end
	local s = ns.Ledger:StandingOf(name)
	ns.Print("%s: EP %d, GP %d, PR %.2f", name, s.ep, s.gp, s.pr)
	local alts = ns.AltsOf(name)
	if #alts > 0 then
		print("  alts: " .. table.concat(alts, ", "))
	end
	for _, row in ipairs(ns.Ledger:Recent(name, 10)) do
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

SLASH_SOTEPGP1 = "/sotepgp"
SlashCmdList.SOTEPGP = function(input)
	local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	command = command:lower()

	if command == "" or command == "show" or command == "epgp" then
		ns.Window:Toggle("epgp")
	elseif command == "raids" or command == "loot" or command == "attendance" or command == "logs" then
		ns.Window:Toggle(command)
	elseif command == "me" then
		show(ns.PlayerName())
	elseif command == "config" then
		ns.Options:Open()
	elseif command == "sync" then
		ns.Sync:Query()
		ns.Print("asked the officers for rows.")
	elseif command == "boss" then
		if not officerOnly() then
			return
		end
		local kill = ns.LootCouncil.lastKill
		if not kill then
			ns.Print("no boss kill seen since login.")
			return
		end
		ns.LootCouncil:AwardBoss(kill.encounterID, kill.name, kill.difficulty)
	elseif command == "raidep" then
		if not officerOnly() then
			return
		end
		local amount, reason = splitAmount(rest)
		if not amount or not IsInRaid() then
			ns.Print("/sotepgp raidep <amount> [reason], in a raid.")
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
			ns.Print("/sotepgp %s <amount> <First Last>", command)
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
			ns.Print("/sotepgp bossep <amount> <boss name>")
			return
		end
		ns.Pricing:SetBossEP(boss, amount)
		ns.Print("%s gives %d EP.", boss, amount)
	elseif command == "price" then
		if not officerOnly() then
			return
		end
		local clear = rest:match("^clear%s+(.+)$")
		if clear then
			local itemID = ns.ItemIdFromLink(clear) or tonumber(clear)
			if itemID then
				ns.Pricing:ClearItemGP(itemID)
				ns.Print("%s uses the formula again.", clear)
			else
				ns.Print("/sotepgp price clear <item link>")
			end
			return
		end
		if rest == "" then
			ns.Options:Open()
			LibStub("AceConfigDialog-3.0"):SelectGroup("SoTEPGP", "prices")
			return
		end
		local amount, link = splitAmount(rest)
		local itemID = ns.ItemIdFromLink(link) or tonumber(link)
		if not amount or not itemID then
			ns.Print("/sotepgp price <amount> <item link>")
			return
		end
		ns.Pricing:SetItemGP(itemID, amount)
		ns.Print("%s costs %d GP.", link, amount)
	elseif command == "alts" then
		local list = {}
		for alt, link in pairs(ns.db.alts) do
			if link.main then
				list[#list + 1] = alt .. " -> " .. link.main
			end
		end
		table.sort(list)
		ns.Print(#list > 0 and ("alts: " .. table.concat(list, ", ")) or "no alts linked.")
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
			ns.Print("/sotepgp alt <Alt Name> to <Main Name>, or /sotepgp alt <Alt Name> -")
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
			ns.Print("%s already decayed this week (%s, %d players). Again on purpose: /sotepgp decay force",
				tostring(done.by or "?"), date("%a %H:%M", done.t), done.rows)
			return
		end
		if rest ~= "confirm" and rest ~= "force" then
			ns.Print("this takes %d %% of everyone's EP and GP. /sotepgp decay confirm", pct)
			return
		end
		local rows = ns.Ledger:Decay(pct, rest == "force")
		ns.Announce("action", "%d %% decay: %d players.", pct, #rows)
	else
		local name = (command .. " " .. rest):gsub("%s+$", "")
		if ns.Ledger:Standings()[ns.MainOf(name)] then
			show(name)
		else
			help()
		end
	end
end

SoT.commands.epgp = function(rest)
	SlashCmdList.SOTEPGP(rest)
end
