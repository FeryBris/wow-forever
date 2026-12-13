-- Which wing of a split dungeon each boss encounter belongs to: Dire Maul,
-- Stratholme, Blackrock Spire and Scarlet Monastery are one instance each to
-- the game (GetInstanceInfo), but a group runs one wing at a time. Generated
-- from the website's dungeon journal (forever-dungeon-journal.json), as SoT
-- Companion's own table; a dungeon run is split when its wing changes.

local _, SoT = ...
local ns = SoT.raid

ns.Wings = {
	[343] = "Dire Maul: East", -- Zevrim Thornhoof
	[344] = "Dire Maul: East", -- Hydrospawn
	[345] = "Dire Maul: East", -- Lethtendris
	[346] = "Dire Maul: East", -- Alzzin the Wildshaper
	[362] = "Dire Maul: North", -- Guard Mol'dar
	[363] = "Dire Maul: North", -- Stomper Kreeg
	[364] = "Dire Maul: North", -- Guard Fengus
	[365] = "Dire Maul: North", -- Guard Slip'kik
	[366] = "Dire Maul: North", -- Captain Kromcrush
	[367] = "Dire Maul: North", -- Cho'Rush the Observer
	[368] = "Dire Maul: North", -- King Gordok
	[347] = "Dire Maul: West", -- Illyanna Ravenoak
	[348] = "Dire Maul: West", -- Magister Kalendris
	[349] = "Dire Maul: West", -- Immol'thar
	[350] = "Dire Maul: West", -- Tendris Warpwood
	[361] = "Dire Maul: West", -- Prince Tortheldrin
	[267] = "Lower Blackrock Spire", -- Highlord Omokk
	[268] = "Lower Blackrock Spire", -- Shadow Hunter Vosh'gajin
	[269] = "Lower Blackrock Spire", -- War Master Voone
	[270] = "Lower Blackrock Spire", -- Mother Smolderweb
	[271] = "Lower Blackrock Spire", -- Urok Doomhowl
	[272] = "Lower Blackrock Spire", -- Quartermaster Zigris
	[273] = "Lower Blackrock Spire", -- Gizrul the Slavener
	[274] = "Lower Blackrock Spire", -- Halycon
	[275] = "Lower Blackrock Spire", -- Overlord Wyrmthalak
	[448] = "Scarlet Monastery: Armory", -- Herod
	[449] = "Scarlet Monastery: Cathedral", -- High Inquisitor Fairbanks
	[450] = "Scarlet Monastery: Cathedral", -- High Inquisitor Whitemane
	[444] = "Scarlet Monastery: Graveyard", -- Interrogator Vishas
	[445] = "Scarlet Monastery: Graveyard", -- Bloodmage Thalnos
	[446] = "Scarlet Monastery: Library", -- Houndmaster Loksey
	[447] = "Scarlet Monastery: Library", -- Arcanist Doan
	[472] = "Stratholme: Living", -- The Unforgiven
	[473] = "Stratholme: Living", -- Hearthsinger Forresten
	[474] = "Stratholme: Living", -- Timmy the Cruel
	[475] = "Stratholme: Living", -- Cannon Master Willey
	[476] = "Stratholme: Living", -- Malor the Zealous
	[477] = "Stratholme: Living", -- Archivist Galford
	[478] = "Stratholme: Living", -- Balnazzar
	[2798] = "Stratholme: Living", -- Postmaster Malown
	[479] = "Stratholme: Undead", -- Baroness Anastari
	[480] = "Stratholme: Undead", -- Nerub'enkan
	[481] = "Stratholme: Undead", -- Maleki the Pallid
	[482] = "Stratholme: Undead", -- Magistrate Barthilas
	[483] = "Stratholme: Undead", -- Ramstein the Gorger
	[484] = "Stratholme: Undead", -- Baron Rivendare
	[276] = "Upper Blackrock Spire", -- Pyroguard Emberseer
	[277] = "Upper Blackrock Spire", -- Solakar Flamewreath
	[278] = "Upper Blackrock Spire", -- Warchief Rend Blackhand
	[279] = "Upper Blackrock Spire", -- The Beast
	[280] = "Upper Blackrock Spire", -- General Drakkisath
	[3062] = "Upper Blackrock Spire", -- Pyroguard Emberseer
	[3063] = "Upper Blackrock Spire", -- Warchief Rend Blackhand
	[3068] = "Upper Blackrock Spire", -- The Beast
	[3069] = "Upper Blackrock Spire", -- General Drakkisath
	[3070] = "Upper Blackrock Spire", -- Lord Valthalak
}
