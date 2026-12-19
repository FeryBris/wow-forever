-- Help.lua's sections in Czech: the same sections, lines and commands in the
-- same order (tools/sim/web_data_sim.py checks that). Names of tabs and buttons
-- stay as they are in the window.

local _, SoT = ...
local Window = SoT.window

local HAVE = Window.HAVE

function Window.HelpCs()
	local commands = {
		{ "/sot" .. (SoT.OpenWindow and " me" or ""), "Tohle okno." },
		{ "/sot guild", "Záložka Guild." },
		{ "/sot bis, or /bis", "BiS listy." },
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
			{ head = "Co se odesílá" },
			"Jen tvoje vlastní postavy, a to jen ty v guildě: gear, talenty, questy a podobně. Combat logy jsou zvláštní addon, SoT Logs, pro toho, kdo je chce nahrávat.",
		} },
		{ title = "Guild", lines = {
			{ head = "EPGP" },
			"EP dostáváš za raidy, GP platíš za loot. PR je EP děleno GP: čím je vyšší, tím dřív dostaneš item. Alt má EPGP společné s mainem.",
			"History ukáže každou změnu a její důvod. All loot ukáže všechno, co jsi kdy dostal.",
			{ head = "Coming raids" },
			"Naplánované raidy, kolik lidí přijde a tvoje odpověď. Odpovídá se na webu nebo na Discordu.",
			"Signups ukáže, kdo jde na raid, který právě běží nebo začne do jednoho dne. Raid leader nebo assistant může všechny pozvat tlačítkem Invite signups.",
			{ head = "Your character on the website" },
			"SoT ukládá tvou postavu sám. Save now ji uloží hned; odešle se po dalším /reload nebo odhlášení.",
		} },
		{ title = "My character", lines = {
			"Tvůj BiS list slot po slotu: item, odkud je, jeho enchant a na konci řádku tvůj další gear do toho slotu.",
			"List vybereš v rozbalovacím menu: guildovní pro tvou classu, nebo ten, který sis udělal.",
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
		{ title = "BiS lists", lines = {
			{ head = "Čí list" },
			"Guild je list naší guildy. Wowhead a další weby jsou jen k nahlédnutí. Mine jsou listy, které si uděláš sám.",
			"Vyber classu a spec a vpravo fázi. Malé ikony na konci řádku jsou další nejlepší itemy do toho slotu.",
			{ head = "Tvoje vlastní listy" },
			"Copy to Mine založí nový list z toho, který je otevřený. Můžeš jich mít až " .. SoT.own.MAX .. ".",
			"Item přidáš tak, že do pole napíšeš jeho název nebo ID, klikneš na něj se Shiftem, nebo ho tam přetáhneš. Podle názvu se hledají itemy, které jsou v ostatních listech. Když nejdřív klikneš na slot, vybereš, kam item přijde.",
			"Rename: napiš název, Enter ho uloží, Esc nechá původní. Delete chce druhé kliknutí.",
			"Tvoje listy se ukládají i pro web, kde je vidí rada.",
		} },
		{ title = "Settings", lines = {
			{ head = "Minimap icon" },
			"Kliknutí otevře tohle okno" .. (SoT.OpenWindow and "" or ", pravé tlačítko nastavení") .. ". Ikonu můžeš kolem minimapy přetáhnout. Když ji schováš, vrátí ji /sot minimap.",
			{ head = "BiS lists on item tooltips" },
			"Tooltip každého itemu řekne, jestli je na tvém BiS listu a pro které specy je BiS.",
		} },
		{ title = "Příkazy", lines = commands },
	}
end
