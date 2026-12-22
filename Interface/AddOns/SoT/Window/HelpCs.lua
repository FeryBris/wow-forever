-- Help.lua's sections in Czech: the same sections, lines and commands in the
-- same order (tools/sim/web_data_sim.py checks that). Names of tabs and buttons
-- are as in Czech.lua.

local _, SoT = ...
local Window = SoT.window

local HAVE = Window.HAVE

function Window.HelpCs()
	local commands = {
		{ "/sot" .. (SoT.OpenWindow and " me" or ""), "Tohle okno." },
		{ "/sot guild", "Záložka Guilda." },
		{ "/sot bis, /bis", "BiS listy." },
		{ "/sot bis war", "List jedné classy, podle začátku jejího anglického názvu." },
		{ "/sot settings", "Nastavení." },
		{ "/sot minimap", "Zapne nebo vypne ikonu u minimapy." },
		{ "/sot export", "Hned uloží tvou postavu pro web." },
		{ "/sot status", "Co je uložené a kdy." },
		{ head = "Když něco nefunguje" },
		{ "/sot quests", "Kolik questů SoT zná a co ještě načítá." },
		{ "/sot quest 1234", "Co SoT ví o jednom questu, podle jeho ID." },
	}
	if not SoT.OpenWindow then -- with SoT_EPGP it opens the council's
		table.insert(commands, 6, { "/sot help", "Tahle nápověda." })
	end
	return {
		{ title = "Začni tady", lines = {
			"SoT ukazuje tvou postavu, BiS listy guildy a tvoje EPGP a ukládá tvoje postavy pro web Stalkers of Time.",
			{ head = "Jak se data dostanou na web" },
			"Všechno přenáší SoT Companion, program v tvém počítači: co SoT uloží, jde na web, a listy, EPGP a raidy z webu jdou zpátky sem.",
			"Hra zapisuje svoje soubory jen při odhlášení nebo po /reload. Když chceš novější data: otevři SoT Companion, počkej, až se synchronizuje, a pak napiš /reload.",
			"Dole v tomhle okně je napsané, jak stará jsou data z webu.",
			"SoT Companion stáhneš na webu guildy: sot.sk/companion. Bez něj SoT dál ukládá tvoje postavy a tvoje vlastní BiS listy, ale z webu sem nic nepřijde.",
			{ head = "Co se odesílá" },
			"Jen tvoje vlastní postavy, a to jen ty v guildě: gear, talenty, questy a podobně. Combat logy jsou zvláštní addon, SoT Logs, pro toho, kdo je chce nahrávat.",
		} },
		{ title = "Guilda", lines = {
			{ head = "EPGP" },
			"Všechno na této záložce přichází z webu přes SoT Companion.",
			"EP dostáváš za raidy, GP platíš za loot. PR je EP děleno GP: čím je vyšší, tím dřív dostaneš item. Alt má EPGP společné s mainem.",
			"Historie ukáže každou změnu a její důvod. Všechen loot ukáže všechno, co jsi kdy dostal.",
			{ head = "Nejbližší raidy" },
			"Naplánované raidy, kolik lidí přijde a tvoje odpověď. Odpovídá se na webu nebo na Discordu.",
			"Přihlášky ukážou, kdo jde na raid, který právě běží nebo začne do jednoho dne. Raid leader nebo assistant může všechny pozvat tlačítkem Pozvat přihlášené.",
			{ head = "Tvoje postava na webu" },
			"SoT ukládá tvou postavu sám. Uložit teď ji uloží hned; SoT Companion ji odešle po dalším /reload nebo odhlášení.",
		} },
		{ title = "Moje postava", lines = {
			"Tvůj BiS list slot po slotu: item, odkud je, jeho enchant a na konci řádku tvůj další gear do toho slotu.",
			"List vybereš v rozbalovacím menu: guildovní pro tvou classu, nebo ten, který sis udělal. Guildovní listy přichází z webu přes SoT Companion.",
			"Podle raidu ukáže jen to, co ti ještě chybí, pod raidem, kde to padá. Podle slotu se vrátíš zpět.",
			{ head = "Ikony" },
			Window.CHECK .. "  Máš ho na sobě. " .. HAVE.equipped.hex .. "Zelený|r okraj znamená na sobě, " .. HAVE.bags.hex .. "modrý|r v bagu nebo v bance.",
			Window.CHECK .. "  Ve sloupci enchantu: má ten enchant, který je v listu.",
			Window.OTHER .. "  Má jiný enchant než v listu. Najeď na něj myší a uvidíš který.",
			Window.CROSS .. "  Nemá enchant.",
			{ head = "Itemy" },
			"Najeď na item myší a uvidíš jeho tooltip. Se Shiftem ho porovnáš s tím, co máš na sobě.",
			"Klikni na něj a uvidíš, jak ho získat. S addonem Questie uvidíš i quest, vendora nebo nepřítele a kliknutím na místo ho ukážeš na mapě.",
			"Pravým tlačítkem ho přidáš do svého listu. Shift a kliknutí vloží jeho link do chatu.",
		} },
		{ title = "BiS listy", lines = {
			{ head = "Čí list" },
			"Guilda je list naší guildy. Wowhead a další weby jsou jen k nahlédnutí. Moje jsou listy, které si uděláš sám.",
			"Listy guildy, Wowheadu a dalších webů přichází z webu přes SoT Companion; web listy z těch stránek stahuje každý týden. Moje fungují i bez něj.",
			"Vyber classu a spec a vpravo fázi. Malé ikony na konci řádku jsou další nejlepší itemy do toho slotu.",
			{ head = "Tvoje vlastní listy" },
			"Zkopírovat si založí nový list z toho, který je otevřený. Můžeš jich mít až " .. SoT.own.MAX .. ".",
			"Item přidáš tak, že do pole napíšeš jeho název nebo ID, klikneš na něj se Shiftem, nebo ho tam přetáhneš. Podle názvu se hledají itemy, které jsou v ostatních listech. Když nejdřív klikneš na slot, vybereš, kam item přijde.",
			"Přejmenovat: napiš název, Enter ho uloží, Esc nechá původní. Smazat chce druhé kliknutí.",
			"SoT Companion přenese tvoje listy i na web, kde je vidí rada.",
		} },
		{ title = "Příkazy", lines = commands },
	}
end
