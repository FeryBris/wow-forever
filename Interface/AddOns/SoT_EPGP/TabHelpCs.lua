-- TabHelp.lua's sections in Czech: the same sections, lines and commands in
-- the same order. Names of tabs and buttons stay as they are in the window.

local _, ns = ...
local SoT = _G.SoT

function ns.HelpCs()
	local all = {
		{ title = "Začni tady", lines = {
			"Tohle je okno rady z addonu SoT EPGP. Nahrává guildovní raidy pro web a spolu s RCLootCouncil vede EPGP.",
			{ head = "Jak probíhá raid" },
			"1. Raid leader nebo assistant může pozvat všechny přihlášené: /sot raid invite.",
			"2. Nahrávání začne samo, jakmile jste v raid skupině uvnitř raidu. Když v raidu nikdo nenahrává, SoT upozorní raid leadera, assistanty a officery.",
			"3. Zabitý boss dává EP a item přidělený v RCLootCouncil účtuje GP.",
			"4. Raid skončí sám po 30 minutách venku, nebo tlačítkem End raid. Po /reload nebo odhlášení ho SoT Companion nahraje na web.",
			{ head = "Officeři" },
			"Officeři jsou ranky, které guild master vybral v nastavení EPGP. Jen oni můžou měnit EP a GP. Změny si officeři mezi sebou posílají přímo ve hře.",
		} },
		{ title = "Raids", lines = {
			"Vlevo jsou nahrané raidy, vpravo ten vybraný: jeho hráči, lavička, bossové a loot.",
			{ head = "Co se nahrává" },
			"Jen guildovní raidy: raid skupina uvnitř raidu, ve které je aspoň polovina z guildy. Dungeony a pug raidy se na web dostanou z combat logů.",
			"Start raid začne nahrávat ručně, kdekoli. Takové nahrávání skončí jen tlačítkem End raid.",
			{ head = "Lavička" },
			"Každý ve skupině určené pro lavičku (7 a 8, pokud to v Settings nezměníš) je na lavičce a zůstane na ní, i když ze skupiny odejde. Přesun do jiné skupiny ho z ní vezme. Někoho mimo raid přidáš pod tabulkou Bench. Lavička dostává svůj podíl z EP za každého bosse.",
			{ head = "Opravy" },
			"Řádek pod každou tabulkou přidá hráče, zabitého bosse nebo item. Když zabitého bosse přidá officer, dostanou za něj EP i ti, kdo tehdy v raidu byli.",
			"Pravým tlačítkem na raid, hráče, bosse nebo item ho přejmenuješ, opravíš nebo odebereš.",
		} },
		{ title = "Loot", lines = {
			"Co přidělil RCLootCouncil a co bylo přiděleno ručně, i s tím, kolik to stálo GP.",
			"Award item dole přidělí item ručně: naúčtuje GP a přidá ho do právě nahrávaného raidu. Když se nic nenahrává, web se o itemu nedozví.",
			"Officer může přidělení pravým tlačítkem změnit nebo odebrat. Odebrání vrátí GP.",
			{ head = "Při hlasování" },
			"Hlasovací okno RCLootCouncil ukazuje PR každého hráče. Dvě tlačítka jsou naše: GP je cena itemu, kterou tam officer může změnit; Wants je, kolik lidí v raidu item ještě potřebuje. Najeď na něj myší a uvidíš jména.",
		} },
		{ title = "EPGP", lines = {
			"EP, GP a PR všech. PR je EP děleno součtem GP a základního GP, takže čím je vyšší, tím dřív hráč dostane loot. Alt má EPGP společné s mainem.",
			"Najeď na hráče myší a uvidíš jeho poslední změny. Kliknutím ho dáš do pole Player.",
			{ head = "Přidělení EP a GP" },
			"Officer vyplní množství a důvod. Záporné číslo odebírá. EP to raid dostane každý v raid skupině i na lavičce.",
			{ head = "Řádek dole" },
			"Hodnoty, které teď platí, a kdy tenhle počítač naposledy dostal změny od jiného officera.",
		} },
		{ title = "Attendance", lines = {
			"Na kolika raidech a u kolika zabitých bossů každý hráč byl, včetně lavičky.",
			"Počítá se z EP za bosse, takže večer bez zabitého bosse nebo s bossem bez EP se nepočítá.",
		} },
		{ title = "Logs", lines = {
			"Každá změna EP a GP, nejnovější nahoře: kdo, kolik, proč a od koho.",
			"Nic se tu nikdy nemaže. Undo selected zapíše nový řádek, který ten původní vrátí zpátky.",
		} },
		{ title = "Settings", lines = {
			{ head = "Raid recording" },
			"Nejnižší kvalita lootu, která se nahrává, a které raid skupiny jsou lavička. Jen pro tebe, ostatním officerům se to neposílá.",
			{ head = "EPGP settings" },
			"Základní GP, minimální EP, decay, EP za bosse, podíl lavičky, ceny jednotlivých itemů a kam se změny oznamují. Měnit je můžou jen officeři; hodnoty se pošlou všem officerům, oznamování má každý vlastní.",
		} },
		{ title = "Příkazy", lines = {
			{ head = "Okna" },
			{ "/sot", "Tohle okno, na záložce, kterou jsi měl naposledy." },
			{ "/sot raids", "Záložka Raids. Stejně i loot, epgp, attendance a logs." },
			{ "/sot config", "Záložka Settings." },
			{ "/sot help", "Tahle nápověda." },
			{ head = "Raid" },
			{ "/sot raid", "Co se právě nahrává." },
			{ "/sot raid start [name]", "Začne nahrávat ručně. Skončí se taky jen ručně." },
			{ "/sot raid end", "Ukončí nahrávání." },
			{ "/sot raid invite", "Pozve ty, kdo se přihlásili na webu. S all i ty nejisté. S list jen ukáže, koho." },
			{ "/sot raid bench", "Kdo je na lavičce." },
			{ "/sot raid bench add First Last", "Dá někoho na lavičku. S remove ho z ní vezme." },
			{ "/sot raid boss Name", "Přidá zabitého bosse, který se nezachytil." },
			{ "/sot raid list", "Dokončené raidy." },
			{ head = "EPGP" },
			{ "/sot epgp me", "Tvoje EP, GP, PR a poslední změny." },
			{ "/sot epgp First Last", "Totéž pro jiného hráče." },
			{ "/sot epgp alts", "Který alt patří ke kterému mainu." },
			{ "/sot epgp sync", "Hned se zeptá ostatních officerů na změny." },
			{ head = "EPGP pro officery" },
			{ "/sot epgp ep 10 First Last", "Dá hráči EP. Záporné číslo odebere." },
			{ "/sot epgp gp 10 First Last", "Dá hráči GP." },
			{ "/sot epgp raidep 10 reason", "Dá EP raidu i lavičce." },
			{ "/sot epgp boss", "Dá EP za posledního zabitého bosse, pokud je ještě nikdo nedal." },
			{ "/sot epgp bossep 20 Boss", "Nastaví, kolik EP boss dává." },
			{ "/sot epgp price 50 [item]", "Nastaví GP itemu; 0 je zadarmo. Item vložíš do příkazu kliknutím se Shiftem." },
			{ "/sot epgp price clear [item]", "Vrátí cenu podle vzorce." },
			{ "/sot epgp undo ID", "Vrátí změnu zpátky. ID je na konci řádku ve výpisu /sot epgp First Last." },
			{ "/sot epgp alt Alt to Main", "Propojí alta: jeho EP a GP od teď jdou mainovi." },
			{ "/sot epgp alt Alt -", "Zruší propojení." },
			{ "/sot epgp decay", "Řekne, kolik by týdenní decay vzal a jak ho potvrdit." },
			{ head = "Když něco nefunguje" },
			{ "/sot raid debug on / off", "Ukládá podrobný záznam toho, co nahrávání vidí." },
		} },
	}
	if SoT.commands.inspect then -- SoT_Guild
		local commands = all[#all].lines
		for _, line in ipairs({
			{ head = "Guilda, pro guild mastera" },
			{ "/sot export", "Uloží pro web členy guildy, ranky a guild log." },
			{ "/sot status", "Kdy se to naposledy uložilo." },
			{ "/sot inspect", "U kolika členů je uložený gear. S on nebo off čtení zapne nebo vypne." },
		}) do
			table.insert(commands, #commands - 1, line)
		end
		local settings = all[#all - 1].lines
		settings[#settings + 1] = { head = "Guild" }
		settings[#settings + 1] = "Čtení gearu členů guildy poblízku: web tak zná i gear těch, kdo SoT nemají. Nikdy neběží v combatu a vlastní data člena mají vždy přednost."
	end
	return all
end
