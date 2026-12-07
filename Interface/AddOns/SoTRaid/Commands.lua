-- /sotraid: status, bench list, finishing a raid, settings.

local _, ns = ...

local QUALITY_NAMES = { [2] = "uncommon", [3] = "rare", [4] = "epic", [5] = "legendary" }

local function help()
	ns.Print("commands:")
	print("  /sotraid - what is being recorded")
	print("  /sotraid show - the SoT window, Raids tab (needs SoTEPGP)")
	print("  /sotraid bench add <First Last> | remove <First Last> | list - groups "
		.. table.concat(SoTRaidDB.settings.benchGroups, " and ") .. " are the bench by themselves")
	print("  /sotraid benchgroups 7 8 | none - raid groups that are the bench")
	print("  /sotraid start [name] - record a raid now (ends only with /sotraid end)")
	print("  /sotraid boss <name> - a kill that wasn't caught")
	print("  /sotraid end - finish the raid now")
	print("  /sotraid list - recorded raids waiting for SoT Companion")
	print("  /sotraid quality 2-5 - lowest item quality recorded (now " .. tostring(SoTRaidDB.settings.minQuality) .. ")")
	print("  /sotraid config - settings (also in the game's options, AddOns > SoT Raid)")
	print("  /sotraid autolog on|off - combat log on in raids and dungeons, for SoT Companion (now "
		.. (SoTRaidDB.settings.autoLog == false and "off" or "on") .. ")")
	print("  /sotraid debug on|off - log raw event data to SavedVariables")
	print("  /sotraid journal - read the game's Encounter Journal (raids and bosses for the lists)")
end

local function status()
	local raid = ns.Tracker:Current()
	if not raid then
		ns.Print("not recording. A raid starts when you're in a raid group inside a raid instance.")
		return
	end
	ns.Print("%s (%s) since %s: %d players, %d bench, %d bosses, %d items.", tostring(raid.zone),
		tostring(raid.difficulty), date("%H:%M", raid.start), ns.Count(raid.players), ns.Count(raid.bench),
		#raid.bosses, #raid.loot)
end

local function bench(action, name)
	local raid = ns.Tracker:Current()
	if action == "list" or not action then
		if not raid or not next(raid.bench) then
			ns.Print("the bench is empty.")
			return
		end
		local names = {}
		for benched in pairs(raid.bench) do
			names[#names + 1] = benched
		end
		table.sort(names)
		ns.Print("bench: %s", table.concat(names, ", "))
		return
	end
	if not raid then
		ns.Print("no raid is being recorded.")
		return
	end
	if not name or name == "" then
		ns.Print("whose name? /sotraid bench %s First Last", action)
		return
	end
	name = ns.CanonicalName(name)
	if action == "add" then
		raid.bench[name] = true
		ns.Print("%s is on the bench.", name)
	elseif action == "remove" then
		raid.bench[name] = nil
		ns.Print("%s is off the bench.", name)
	end
	ns.Tracker:Snapshot()
end

local function list()
	local ids = {}
	for id in pairs(SoTRaidDB.raids) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	if #ids == 0 then
		ns.Print("no finished raids yet.")
		return
	end
	for _, id in ipairs(ids) do
		local raid = SoTRaidDB.records[id]
		if raid then
			print(string.format("  %s %s: %d players, %d bosses, %d items%s", date("%Y-%m-%d %H:%M", raid.start),
				tostring(raid.zone), ns.Count(raid.players), #raid.bosses, #raid.loot,
				SoTRaidDB.raids[id].lootJson and ", RCLootCouncil awards" or ""))
		end
	end
end

SLASH_SOTRAID1 = "/sotraid"
SlashCmdList.SOTRAID = function(input)
	local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	command = command:lower()
	if command == "" then
		status()
	elseif command == "bench" then
		local action, name = rest:match("^(%S*)%s*(.-)$")
		bench(action ~= "" and action:lower() or nil, name)
	elseif command == "start" then
		if ns.Tracker:StartManual(rest) then
			ns.Print("started by hand; /sotraid end finishes it.")
		else
			ns.Print("a raid is already being recorded.")
		end
	elseif command == "boss" then
		if SoTRaid_AddBoss(rest) then
			ns.Print("%s killed.", rest)
		else
			ns.Print("no raid is being recorded, or no boss name.")
		end
	elseif command == "end" then
		if ns.Tracker:Current() then
			ns.Tracker:Snapshot()
			ns.Tracker:Finish("ended by hand")
		else
			ns.Print("no raid is being recorded.")
		end
	elseif command == "list" then
		list()
	elseif command == "show" then
		-- The SoT window lives in SoTEPGP (it needs RCLootCouncil's libraries).
		if SoTEPGP_Open then
			SoTEPGP_Open("raids")
		else
			ns.Print("the raids window comes with SoTEPGP; /sotraid list shows them here.")
		end
	elseif command == "benchgroups" then
		local groups = {}
		for n in rest:gmatch("%d+") do
			n = tonumber(n)
			if n >= 1 and n <= 8 then
				groups[#groups + 1] = n
			end
		end
		if #groups == 0 and rest:lower() ~= "none" then
			ns.Print("bench groups: %s. /sotraid benchgroups 7 8 or none.",
				#SoTRaidDB.settings.benchGroups > 0 and table.concat(SoTRaidDB.settings.benchGroups, ", ") or "none")
			return
		end
		SoTRaidDB.settings.benchGroups = groups
		ns.Print("bench groups: %s.", #groups > 0 and table.concat(groups, ", ") or "none")
		ns.Tracker:Snapshot()
	elseif command == "quality" then
		local q = tonumber(rest)
		if q and QUALITY_NAMES[q] then
			SoTRaidDB.settings.minQuality = q
			ns.Print("recording %s items and better.", QUALITY_NAMES[q])
		else
			ns.Print("quality is 2 (uncommon) to 5 (legendary).")
		end
	elseif command == "journal" then
		ns.Known:Journal()
	elseif command == "config" or command == "options" then
		if not ns.Options:Open() then
			ns.Print("settings need RCLootCouncil (AceConfig); use the /sotraid commands.")
		end
	elseif command == "autolog" then
		if rest == "on" or rest == "off" then
			SoTRaidDB.settings.autoLog = rest == "on"
		end
		ns.Print("combat log on in raids and dungeons: %s.", SoTRaidDB.settings.autoLog == false and "off" or "on")
	elseif command == "debug" then
		SoTRaidDB.settings.debug = rest == "on"
		ns.Print("debug log %s.", SoTRaidDB.settings.debug and "on" or "off")
	else
		help()
	end
end
