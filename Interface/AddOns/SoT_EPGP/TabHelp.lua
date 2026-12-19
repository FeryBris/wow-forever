-- Help tab: what the council's tabs do, and every command. The page itself is
-- SoT's (Window\Help.lua); a section: { title, lines }.

local _, ns = ...
local SoT = _G.SoT

local Tab = {}
ns.Tabs = ns.Tabs or {}
ns.Tabs.help = Tab

local function sections()
	local all = {
		{ title = "Start here", lines = {
			"This is the council's window, from the addon SoT EPGP. It records guild raids for the website and keeps EPGP together with RCLootCouncil.",
			"Every member has the other window: /sot me opens it, and it has its own help.",
			{ head = "A raid night" },
			"1. The raid's leader or an assistant can invite everyone who signed up: /sot raid invite.",
			"2. The recording starts by itself once you're in a raid group inside a raid instance. If nobody in the raid records, SoT warns the leader, the assistants and the officers.",
			"3. A boss kill gives EP, and an item awarded in RCLootCouncil charges GP.",
			"4. The raid ends by itself after 30 minutes outside, or with End raid. After /reload or logout, SoT Companion uploads it.",
			{ head = "Officers" },
			"Officers are the guild ranks the guild master picked in the EPGP settings. Only they can change EP and GP. The changes travel between officers in the game.",
		} },
		{ title = "Raids", lines = {
			"On the left are the recorded raids; on the right the selected one: its players, bench, bosses and loot.",
			{ head = "What is recorded" },
			"Guild raids only: a raid group in a raid instance with at least half of it from the guild. Dungeons and pug raids come to the website from combat logs instead.",
			"Start raid records one by hand, anywhere. That one ends only with End raid.",
			{ head = "The bench" },
			"Everyone in a bench group (7 and 8, unless you change it in Settings) is on the bench, and stays on it after leaving the group. Moving to another group takes them off. Add someone outside the raid under the Bench table. The bench gets its share of every boss's EP.",
			{ head = "Corrections" },
			"The row under each table adds a player, a boss kill or an item. An officer who adds a boss kill also gives its EP to who was in the raid then.",
			"Right-click a raid, player, boss or item to rename, correct or remove it.",
		} },
		{ title = "Loot", lines = {
			"What RCLootCouncil awarded, and what was awarded by hand, with the GP it cost.",
			"Award item at the bottom gives one by hand: it charges GP and adds the item to the raid being recorded. Without a recording the website doesn't get the item.",
			"Officers can right-click an award to change or remove it. Removing it gives the GP back.",
			{ head = "While voting" },
			"RCLootCouncil's voting window shows each player's PR. Two buttons are ours: GP is the item's price, which an officer can change there; Wants is how many in the raid still need the item. Hover it for the names.",
		} },
		{ title = "EPGP", lines = {
			"Everyone's EP, GP and PR. PR is EP divided by GP plus the base GP, so the higher it is, the sooner a player gets loot. Alts share their main's.",
			"Hover a player for their last changes. Click one to put them in the Player box.",
			{ head = "Giving EP and GP" },
			"Officers fill in the amount and a reason. A negative amount takes away. EP to raid goes to everyone in the raid group and the bench.",
			{ head = "The line at the bottom" },
			"The values that apply now, and when this computer last got changes from another officer.",
		} },
		{ title = "Attendance", lines = {
			"How many raid nights and boss kills each player was there for, the bench included.",
			"It's counted from the EP given for bosses, so a night without a kill, or with a boss without EP, doesn't count.",
		} },
		{ title = "Logs", lines = {
			"Every change of EP and GP, newest first: who, how much, why and by whom.",
			"Nothing is ever deleted here. Undo selected writes a new row that takes the old one back.",
		} },
		{ title = "Settings", lines = {
			{ head = "Raid recording" },
			"The lowest quality of loot that is recorded, and which raid groups are the bench. Only for you, not sent to other officers.",
			{ head = "EPGP settings" },
			"Base GP, minimum EP, decay, EP per boss, the bench's share, prices of single items, and where changes are announced. Only officers can change them; the values go to every officer, the announcements are your own.",
		} },
		{ title = "Commands", lines = {
			{ head = "Windows" },
			{ "/sot", "This window, on the tab you had last." },
			{ "/sot raids", "The Raids tab. The same for loot, epgp, attendance and logs." },
			{ "/sot config", "The Settings tab." },
			{ "/sot help", "This help." },
			{ "/sot me", "The members' window." },
			{ head = "Raid" },
			{ "/sot raid", "What is being recorded now." },
			{ "/sot raid start [name]", "Starts recording by hand. It ends only by hand too." },
			{ "/sot raid end", "Ends the recording." },
			{ "/sot raid invite", "Invites who signed up on the website. With all: the tentative too. With list: only shows who." },
			{ "/sot raid bench", "Who is on the bench." },
			{ "/sot raid bench add First Last", "Puts someone on the bench. With remove: takes them off." },
			{ "/sot raid boss Name", "Adds a boss kill that wasn't caught." },
			{ "/sot raid list", "The finished raids." },
			{ head = "EPGP" },
			{ "/sot epgp me", "Your EP, GP, PR and last changes." },
			{ "/sot epgp First Last", "The same for another player." },
			{ "/sot epgp alts", "Which alt belongs to which main." },
			{ "/sot epgp sync", "Asks the other officers for changes now." },
			{ head = "EPGP, for officers" },
			{ "/sot epgp ep 10 First Last", "Gives a player EP. A negative amount takes it." },
			{ "/sot epgp gp 10 First Last", "Gives a player GP." },
			{ "/sot epgp raidep 10 reason", "Gives EP to the raid and the bench." },
			{ "/sot epgp boss", "Gives the EP for the last boss kill, if nobody did yet." },
			{ "/sot epgp bossep 20 Boss", "Sets how much EP a boss gives." },
			{ "/sot epgp price 50 [item]", "Sets an item's GP; 0 is free. Shift-click the item into the command." },
			{ "/sot epgp price clear [item]", "Back to the price from the formula." },
			{ "/sot epgp undo ID", "Takes a change back. The ID is at the end of a row in /sot epgp First Last." },
			{ "/sot epgp alt Alt to Main", "Links an alt: from now on its EP and GP go to the main." },
			{ "/sot epgp alt Alt -", "Removes the link." },
			{ "/sot epgp decay", "Says what the weekly decay would take, and how to confirm it." },
			{ head = "If something is wrong" },
			{ "/sot raid debug on / off", "Keeps a detailed log of what the recording sees." },
		} },
	}
	if SoT.commands.inspect then -- SoT_Guild
		local commands = all[#all].lines
		for i, line in ipairs({
			{ head = "Guild, for the guild master" },
			{ "/sot export", "Saves the guild's members, ranks and log for the website, and your character." },
			{ "/sot status", "When that was last saved." },
			{ "/sot inspect", "How many members' gear is saved. With on or off: turns reading it on or off." },
		}) do
			table.insert(commands, #commands - 1, line)
		end
		local settings = all[#all - 1].lines
		settings[#settings + 1] = { head = "Guild" }
		settings[#settings + 1] = "Reading the gear of guild members near you lets the website know the gear of members without SoT. It never runs in combat, and a member's own data always wins."
	end
	return all
end

function Tab:Holder()
	if not self.holder then
		self.holder = CreateFrame("Frame")
		self.page = SoT.window.HelpPage(self.holder, sections())
	end
	return self.holder
end

function Tab:Fit(width)
	if width > 0 then
		self.page:Fit(width)
	end
end

function Tab:Refresh() end
