-- /sot raid: what is recorded, the bench, starting and ending by hand. What
-- each does: TabHelp.lua. The settings: the council window (TabSettings.lua).

local SoT = _G.SoT
local L = SoT.L
local ns = SoT.raid
if SoT.commands.raid then
	return -- SoT before 1.22.0 brings its own
end

local function status()
	local raid = ns.Tracker:Current()
	if not raid then
		ns.Print(L("not recording. A raid starts when you're in a raid group inside a raid instance."))
		return
	end
	ns.Print(L("%s (%s) since %s: %d players, %d bench, %d bosses, %d items."), tostring(raid.zone),
		tostring(raid.difficulty), date("%H:%M", raid.start), ns.Count(raid.players), ns.Count(raid.bench),
		#raid.bosses, #raid.loot)
end

local function bench(action, name)
	local raid = ns.Tracker:Current()
	if action == "list" or not action then
		if not raid or not next(raid.bench) then
			ns.Print(L("the bench is empty."))
			return
		end
		local names = {}
		for benched in pairs(raid.bench) do
			names[#names + 1] = benched
		end
		table.sort(names)
		ns.Print(L("bench: %s"), table.concat(names, ", "))
		return
	end
	if not raid then
		ns.Print(L("no raid is being recorded."))
		return
	end
	if not name or name == "" then
		ns.Print(L("whose name? /sot raid bench %s First Last"), action)
		return
	end
	name = ns.CanonicalName(name)
	if action == "add" then
		raid.bench[name] = true
		ns.Print(L("%s is on the bench."), name)
	elseif action == "remove" then
		raid.bench[name] = nil
		ns.Print(L("%s is off the bench."), name)
	end
	ns.Tracker:Snapshot()
end

local function list()
	local ids = {}
	for id in pairs(SoTDB.raid.raids) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	if #ids == 0 then
		ns.Print(L("no finished raids yet."))
		return
	end
	for _, id in ipairs(ids) do
		local raid = SoTDB.raid.records[id]
		if raid then
			print(string.format(L("  %s %s: %d players, %d bosses, %d items%s"), date("%Y-%m-%d %H:%M", raid.start),
				tostring(raid.zone), ns.Count(raid.players), #raid.bosses, #raid.loot,
				SoTDB.raid.raids[id].lootJson and L(", RCLootCouncil awards") or ""))
		end
	end
end

SoT.commands.raid = function(input)
	local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	command = command:lower()
	if command == "" then
		status()
	elseif command == "bench" then
		local action, name = rest:match("^(%S*)%s*(.-)$")
		bench(action ~= "" and action:lower() or nil, name)
	elseif command == "start" then
		if ns.Tracker:StartManual(rest) then
			ns.Print(L("started by hand; /sot raid end finishes it."))
		else
			ns.Print(L("a raid is already being recorded."))
		end
	elseif command == "boss" then
		if SoTRaid_AddBoss(rest) then
			ns.Print(L("%s killed."), rest)
		else
			ns.Print(L("no raid is being recorded, or no boss name."))
		end
	elseif command == "end" then
		if ns.Tracker:Current() then
			ns.Tracker:Snapshot()
			ns.Tracker:Finish("ended by hand")
		else
			ns.Print(L("no raid is being recorded."))
		end
	elseif command == "list" then
		list()
	elseif command == "invite" then
		ns.Invite:Run(rest:lower())
	elseif command == "debug" then
		SoTDB.raid.settings.debug = rest == "on"
		ns.Print(SoTDB.raid.settings.debug and L("debug log on.") or L("debug log off."))
	else
		ns.Print(L("no such command: %s. /sot help"), command)
	end
end

SoT.commands.config = function()
	SoTEPGP_Open("settings")
end
