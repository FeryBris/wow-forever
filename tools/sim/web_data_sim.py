"""SoT_WebData features: SoT_EPGP Wants (BiS needs, wishlist, WoW Forever BiS),
SoT's BiS tooltip (Bis.lua) and /sot raid invite, with stubbed game APIs. Run from the game folder:
PYTHONPATH=<lupa> python3 tools/sim/web_data_sim.py"""
from lupa import lua51

A = 'Interface/AddOns/'

def runtime():
    L = lua51.LuaRuntime()
    L.execute(r'''
clock = 1797077049
function GetServerTime() return clock end
date = os.date
printed = {}
function print(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring(select(i, ...)) end printed[#printed+1] = table.concat(t, " ") end
function CreateFrame() return { RegisterEvent = function(self, e) self.ev = e end, UnregisterEvent = function(self) self.ev = nil end, SetScript = function(self, _, f) self.on = f end } end
timers = {}
C_Timer = { After = function(d, f) timers[#timers+1] = { d, f } end }
function runTimers() table.sort(timers, function(a, b) return a[1] < b[1] end) local t = timers; timers = {}; for _, x in ipairs(t) do x[2]() end end
RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, PRIEST = { r = 1, g = 1, b = 1 } }
-- guild / group
roster = { { "Blue Black", true }, { "Red Off", false }, { "Green Tea", true }, { "Me Self", true }, { "Tent Ative", true } }
function GetNumGuildMembers() return #roster end
function GetGuildRosterInfo(i) local r = roster[i]; return r[1], "x", 1, 60, "Warrior", "", "", "", r[2] end
group = {}  -- names in our group besides us
inRaid = false; leader = true
function IsInRaid() return inRaid end
function IsInGroup() return #group > 0 end
function GetNumGroupMembers() return #group > 0 and #group + 1 or 0 end
function UnitName(u)
  if u == "player" then return "Me", "Self" end
  local i = tonumber(u:match("%d+")); local n = group[i]; if not n then return nil end
  return n:match("^(%S+) (%S+)$")
end
function UnitIsGroupLeader() return leader end
function UnitIsGroupAssistant() return false end
function InCombatLockdown() return false end
invited = {}; converted = 0
C_PartyInfo = { InviteUnit = function(n) invited[#invited+1] = n end, ConvertToRaid = function() converted = converted + 1 end }
SLASH = {}; SlashCmdList = {}
''')
    return L

# --- /sot raid invite -------------------------------------------------------
L = runtime()
L.execute('SoT = { commands = {} }; SoTDB = { raid = { settings = { benchGroups = {} } } }')
load = L.eval('function(src, name) local f = assert(loadstring(src, name)); f("SoT", SoT) end')
L.execute('SoT.raid = {}')
for f in ['SoT/Locale.lua', 'SoT/Czech.lua', 'SoT/Raid/Util.lua', 'SoT/Raid/Invite.lua']:
    load(open(A + f).read(), f)
L.execute(r'''
ns = SoT.raid
-- no data yet
SoT_WebData = nil
ns.Invite:Run("")
assert(printed[#printed]:find("no raid signups yet"), printed[#printed])
SoT_WebData = { raid = { title = "Molten Core", startsAt = clock + 3600, unknown = { "discordguy" }, signups = {
  { name = "Blue Black", answer = "signed" }, { name = "Red Off", answer = "late" }, { name = "Green Tea", answer = "signed" },
  { name = "Tent Ative", answer = "tentative" }, { name = "Bench Guy", answer = "bench" }, { name = "Pug Person", answer = "signed" },
  { name = "Me Self", answer = "signed" }, { name = "blue black", answer = "signed" } } } }
group = { "Green Tea" }
local plan = ns.Invite:Plan(false)
assert(plan.present == 2, plan.present)            -- me + Green Tea
assert(#plan.offline == 1 and plan.offline[1] == "Red Off")
assert(table.concat(plan.invite, ",") == "Blue Black,Pug Person", table.concat(plan.invite, ","))
assert(#plan.skipped == 2)                          -- tentative, bench
assert(#ns.Invite:Plan(true).invite == 3)           -- + tentative
printed = {}
ns.Invite:Run("list")
assert(#timers == 0)
printed = {}
ns.Invite:Run("all")
runTimers()
assert(table.concat(invited, ",") == "Blue Black,Tent Ative,Pug Person", table.concat(invited, ","))
assert(converted == 0)  -- 3 + 2 = 5, a party still fits
-- not leader
invited = {}; leader = false; printed = {}
ns.Invite:Run("")
assert(#invited == 0 and printed[#printed]:find("only the leader"), printed[#printed])
-- solo with many: convert once the first joins
leader = true; group = {}; invited = {}
for i = 1, 6 do table.insert(SoT_WebData.raid.signups, { name = "Extra " .. i, answer = "signed" }) end
ns.Invite:Run("")
runTimers()
assert(#invited == 9, #invited)
''')
print('invite ok')

# --- Wants -----------------------------------------------------------------
L = runtime()
L.execute(open(A + 'WoWForeverBiS/Data.lua').read())
L.execute(r'''
ns = {}
function LibStub() return { GetAddon = function() return nil end } end
SoT = { L = function(t) return t end, Fonts = function() end, TipFonts = function() end }
function ns.IsSecret() return false end
function ns.CanonicalName(n) return n end
function ns.ClassColor(c) local x = RAID_CLASS_COLORS[c]; return x and { r = x.r, g = x.g, b = x.b } end
TooltipDataProcessor = { AddTooltipPostCall = function(_, f) tooltipHook = f end }
Enum = { TooltipDataType = { Item = 0 } }
raidRoster = { { "Blue Black", "WARRIOR" }, { "Holy Guy", "PRIEST" } }
function GetRaidRosterInfo(i) local r = raidRoster[i]; return r[1], 0, 1, 60, "", r[2] end
''')
load = L.eval('function(src, name) local f = assert(loadstring(src, name)); f("SoT_EPGP", ns) end')
load(open(A + 'SoT_EPGP/Wants.lua').read(), 'Wants.lua')
L.execute(r'''
local index = ns.Wants:BisIndex()
local n = 0 for _ in pairs(index) do n = n + 1 end
assert(n > 300, n)
-- a warrior head item from the data: first warrior spec's first head item
local warriorItem
for id, list in pairs(index) do for _, e in ipairs(list) do if e.class == "WARRIOR" and e.pos == 1 and not warriorItem then warriorItem = id end end end
assert(warriorItem)
SoT_WebData = { wishlist = { [warriorItem] = { "Blue Black", "Other One" } } }
inRaid = true; group = { 1 }
function GetNumGroupMembers() return #raidRoster end
local lines, wants = ns.Wants:Lines(warriorItem, true)
assert(#wants.wish == 2)
local text = {}
for _, l in ipairs(lines) do text[#text+1] = l[1] end
text = table.concat(text, "\n")
assert(text:find("SoT wishlist: Blue Black, Other One"), text)
assert(text:find("Blue Black|r") , text)
lastLines = text
-- tooltip hook
ns.Wants:Init()
local added = {}
tooltipHook({ AddLine = function(_, t) added[#added+1] = t end }, { id = warriorItem })
assert(added[1] == "SoT wishlist: Blue Black, Other One")
added = {}
tooltipHook({ AddLine = function(_, t) added[#added+1] = t end }, { id = 1 })
assert(#added == 0)
-- the guild's lists: needs by PR, the third-party list left out
local pr = { ["Blue Black"] = 1.5, ["Holy Guy"] = 2, ["Away One"] = 3 }
ns.db = {}; ns.Ledger = { StandingOf = function(_, n) return { pr = pr[n] or 0 } end }
SoT_WebData = { wishlist = { [warriorItem] = { "Blue Black", "Wish Only" } }, bis = { [warriorItem] = { {} } },
  bisNeeds = { [warriorItem] = { { name = "Blue Black", class = "Warrior", spec = "Fury" }, { name = "Holy Guy", class = "Priest" }, { name = "Away One", class = "Warrior", spec = "Arms" } } } }
lines, wants = ns.Wants:Lines(warriorItem, true)
assert(#wants.bis == 0 and #lines == 5, #lines)
assert(lines[2][1]:find("Away One") and lines[2][1]:find("not in the raid"), lines[2][1])
assert(lines[3][1]:find("Holy Guy|r  PR 2.00"), lines[3][1])
assert(lines[4][1]:find("Blue Black|r %(Fury%)  PR 1.50"), lines[4][1])
SoT_WebData.bisOwn = { [warriorItem] = { { name = "Own One", class = "Warrior", spec = "PvP" }, { name = "Own Two" } } }
lines = ns.Wants:Lines(warriorItem, true); assert(#lines == 6 and lines[6][1] == "On their own lists: Own One (PvP), Own Two")
SoT_WebData.bisOwn = nil
assert(ns.Wants:Count(warriorItem) == 2)       -- in the raid; Blue Black once
inRaid = false
assert(ns.Wants:Count(warriorItem) == 4)
added = {}
tooltipHook({ AddLine = function(_, t) added[#added+1] = t end }, { id = warriorItem })
assert(#added == 2 and added[1]:find("^Still need it: .*Away One.*Holy Guy.*Blue Black"), added[1])
-- no BiS addon, no web data: nothing, no error
WFBIS_DATA = nil; SoT_WebData = nil
assert(#ns.Wants:Lines(1, true) == 0 and ns.Wants:Count(1) == 0)
''')
print(L.eval('lastLines'))
print('wants ok')

# --- SoT's BiS tooltip -----------------------------------------------------
L = runtime()
L.execute(r'''
SoT = { commands = {}, raid = {} }; SoTDB = {}
said = {}; function SoT.Print(m) said[#said+1] = m end
TooltipDataProcessor = { AddTooltipPostCall = function(_, f) tooltipHook = f end }
Enum = { TooltipDataType = { Item = 0 } }
bags = {}
C_Item = { GetItemCount = function(id) return bags[id] or 0 end }
function UnitClass() return "Warrior", "WARRIOR" end
time = function() return clock end
SoT.VERSION = "test"; SoT.Print = function(m) said[#said+1] = m end
SoT.chars = { commands = { export = function() saved = "export" end } }
''')
load = L.eval('function(src, name) local f = assert(loadstring(src, name)); f("SoT", SoT) end')
L.execute(r'''
-- Widgets: any method works; SetText, Show and scripts are kept.
shown = {}
local M = {}
function M:SetText(t) self.text = t end
function M:GetEffectiveScale() return 2 end
function M:GetStringHeight() return 12 end
function M:OverrideText(t) self.text = t end
-- a dropdown: fills at once, then at every Open(), which returns its radios
function M:SetupMenu(f) self.Open = function(d) local out = {} f(d, { SetMinimumWidth = function() end, CreateRadio = function(_, t, on, pick) out[#out + 1] = { t = t, on = on(), pick = pick } end }) return out end self:Open() end
function M:SetChecked(v) self.checked = v end
function M:GetText() return self.text end
function M:HasFocus() return true end
function M:IsVisible() return true end
function M:SetActive(v) self.active = v end
function M:GetChecked() return self.checked end
function M:SetValue(v) self.value = v end
function M:SetHeight(h) self.height = h end
function M:Show() self.visible = true end
function M:Hide() self.visible = false end
function M:SetShown(v) self.visible = v and true or false end
function M:IsShown() return self.visible end
function M:SetScript(e, f) self.scripts[e] = f end
function M:CreateFontString() return widget() end
function M:CreateTexture() return widget() end
function widget() return setmetatable({ scripts = {}, visible = true }, { __index = function(_, k) return M[k] or (k:match("^[A-Z]") and k ~= "TitleText" and k ~= "TitleContainer" and function() end) or nil end }) end
function M:RegisterEvent(e) if e == "BANKFRAME_CLOSED" then bankFrame = self end end
function CreateFrame() return widget() end
UIParent = widget(); UISpecialFrames = {}
GameTooltip = widget(); function GameTooltip:AddLine(t) self.lines = self.lines or {} table.insert(self.lines, t) end
C_Item.GetItemInfo = function(id) if id == 5 then return "Client Ring", "|Hitem:5|h", 4 end end
function GameTooltip:SetOwner(o) self.owner = o end function GameTooltip:GetOwner() return self.owner end
ShoppingTooltip1, ShoppingTooltip2 = widget(), widget(); function GameTooltip_ShowCompareItem() ShoppingTooltip1:Show() end
function IsShiftKeyDown() return shiftDown end
function IsMouseButtonDown() return mouseDown end
C_Item.GetItemIconByID = function() end
asked = {}; C_Item.RequestLoadItemDataByID = function(id) asked[#asked+1] = id end
ITEM_QUALITY_COLORS = { [4] = { hex = "|cffa335ee" } }
function IsModifiedClick() return true end
function hooksecurefunc(t, k, f) local o = t[k]; t[k] = function(...) o(...) f(...) end end
function GetCursorInfo() if cursor then return "item", cursor end end
function ClearCursor() cursor = nil end
LOCS = { [5] = "INVTYPE_FINGER", [6] = "INVTYPE_HEAD", [7] = "INVTYPE_2HWEAPON", [8] = "INVTYPE_WEAPON", [9] = "INVTYPE_BAG" }
C_Item.GetItemInfoInstant = function(id) if LOCS[id] then return id, "", "", LOCS[id] end end
C_Texture = { GetAtlasInfo = function(a) return a ~= "classicon-hunter" and {} or nil end }
C_Container = { GetContainerNumSlots = function(b) return b == 0 and 2 or 0 end, GetContainerItemLink = function(_, s) return bagLinks and bagLinks[s] end }
frame = 0; function GetTime() frame = frame + 1 return frame end
worn = { [1] = "|Hitem:9:2543:0|h" }; function GetInventoryItemLink(_, s) return worn[s] end
C_TooltipInfo = { GetInventoryItem = function() return { lines = { { type = 0, leftText = "Old Helm" }, { type = 15, leftText = "+8 Agility" } } } end,
  GetBagItem = function() return { lines = { { type = 15, leftText = "+30 Spell" } } } end }
ChatFrameUtil = { InsertLink = function(l) linked = l end }
''')
for f in ['SoT/Locale.lua', 'SoT/Czech.lua', 'SoT/Raid/Util.lua', 'SoT/Raid/Invite.lua', 'SoT/Bis.lua', 'SoT/Own.lua'] + ['SoT/Window/%s.lua' % w for w in ('Window', 'Details', 'TabMe', 'TabBis', 'TabRaids', 'TabSettings', 'HelpCs', 'Help', 'Minimap')]:
    load(open(A + f).read(), f)
L.globals().loadDetails = lambda: load(open(A + 'SoT/Window/Details.lua').read(), 'SoT/Window/Details.lua')
L.execute("""LISTS = { Warrior = { "Fury", "Fury 2H", "Arms", "Protection" }, Hunter = { "Weave", "Turret", "Melee", "Survival Weaving", "Survival Melee", "Beast Mastery", "Marksmanship" }, Mage = { "Arcane", "Fire", "Frost" },
  Rogue = { "Mutilate", "Backstab", "Sinister Strike", "Hemorrhage" }, Shaman = { "Elemental", "Enhancement", "Restoration" },
  Paladin = { "Retribution", "Protection", "Holy" }, Warlock = { "Affliction", "Demo Shadow", "Demo Fire", "Destruction" },
  Druid = { "Balance", "Feral DPS", "Feral Tank", "Restoration" }, Priest = { "Discipline", "Holy", "Shadow" } }""")
L.execute(r'''
local function tip(id) local t = {} tooltipHook({ AddLine = function(_, x) t[#t+1] = x end }, { id = id }) return t end
assert(#tip(5) == 0)                                  -- no data at all
SoT_WebData = { bis = {
  [5] = { { class = "Hunter", spec = "Melee", slot = "Ring" }, { class = "Warrior", spec = "Fury", slot = "Ring" }, { class = "Warrior", spec = "Fury", slot = "Ring" }, { class = "Warrior", spec = "Arms", slot = "Ring" } },
  [6] = { { class = "Priest", spec = "Holy", slot = "Head", piece = "Halo" }, { class = "Warrior", spec = "Fury", slot = "Head", piece = "Helm" } } },
  myBis = { ["Me Self"] = { spec = "Fury", items = { [5] = "missing", [6] = "token" } } } }
local t = tip(5)
assert(#t == 3 and t[1] == "SoT BiS (Fury): you need it", t[1])
assert(t[2]:find("Warrior|r: Fury, Arms$") and t[3]:find("Hunter|r: Melee$"), t[2])
bags[5] = 1
assert(tip(5)[1] == "SoT BiS (Fury): you have it")
t = tip(6)
assert(t[1] == "SoT BiS (Fury): you won the token" and t[2]:find("Helm") and t[3]:find("Halo"))
SoT_WebData.myBis = {}
assert(tip(5)[1] == "SoT BiS")
SoTDB.bisTooltip = false; assert(#tip(5) == 0)
SoTDB.bisTooltip = true; assert(#tip(5) == 3)
assert(#tip(7) == 0)
-- the window: nothing from the website yet
local W = SoT.window
for _, key in ipairs({ "me", "bis", "raids", "settings", "help" }) do W:Show(key) assert(W.panels[key].visible) end
assert(W.footer.text:find("Nothing from the website"))
assert(W.tabs.raids.standingText.text:find("SoT Companion brings it") and W.tabs.raids.coming[1][2].text == "Not here yet: SoT Companion brings it from the website.")
local T, Me, R, S = W.tabs.bis, W.tabs.me, W.tabs.raids, W.tabs.settings
SlashCmdList.SOTBIS("")
assert(W.current == "bis" and W.frame:IsShown() and T.empty.visible and not W.panels.me.visible)
SlashCmdList.SOTBIS(""); assert(not W.frame:IsShown())
-- with data
SoT_WebData.updatedAt = clock - 7200
SoT_WebData.myBis = { ["Me Self"] = { spec = "Fury", items = { [5] = "missing", [6] = "missing" } } }
SoT_WebData.bisLists = {
  { class = "Warrior", spec = "Arms", items = { { id = 5, slot = "Ring", name = "Ring" } } },
  { class = "Warrior", spec = "Fury", items = { { id = 5, slot = "Ring", name = "Ring", source = "Boss", zone = "Raid" }, { id = 6, slot = "Head", name = "Helm", source = "Vendor", zone = "Vendor", token = "Tok", enchant = "Ench" } } },
  { class = "Hunter", spec = "Melee", items = { { id = 6, slot = "Head", name = "Helm" } } } }
SlashCmdList.SOTBIS("")
assert(W.footer.text:find("2 h ago"), W.footer.text)
assert(T.list.spec == "Fury" and T.header.text:find("your list") and not T.empty.visible)
assert(T.rows[1].name.text == "|cffa335eeClient Ring|r" and T.rows[1].source.text == "Boss - Raid")
assert(T.rows[1].status.text:find("In bank") and T.rows[2].status.text:find("Need"))   -- 5 is in the bags
assert(T.rows[2].source.text == "Vendor" and asked[1] == 6)
T.rows[2].scripts.OnEnter(T.rows[2])
assert(table.concat(GameTooltip.lines, "|") == "From: Vendor|Token: Tok|Enchant: Ench|Click: how to get it|Right-click: add it to your list")
T.rows[1].scripts.OnClick(T.rows[1]); assert(linked == "|Hitem:5|h")
-- a click: how to get it, without Questie, then with it
function GetCursorPosition() return 300, 400 end
local D, shift = SoT.details, IsModifiedClick; IsModifiedClick = function() return false end
UnitRace = UnitRace or function() return "Orc", "Orc", 2 end; UnitFactionGroup = UnitFactionGroup or function() return "Horde" end
C_QuestLog = C_QuestLog or {}; C_QuestLog.IsQuestFlaggedCompleted = function() return false end; C_QuestLog.IsOnQuest = function() return true end
C_Map = C_Map or {}; C_Map.GetAreaInfo = function() return "Durotar" end
T.rows[1].scripts.OnClick(T.rows[1]); assert(D.frame.visible and D.lines[1].text.text == "Boss - Raid" and D.hint.text:find("Questie"))
T.rows[1].scripts.OnClick(T.rows[1]); assert(not D.frame.visible)
local DB = { Item = { [5] = { questRewards = { 70, 71 }, vendors = { 80 }, npcDrops = {} } },
  Quest = { [70] = { name = "Ring Quest", requiredRaces = 2, startedBy = { { 80 } }, questLevel = 60, preQuestSingle = { 72 } }, [71] = { name = "Human Quest", requiredRaces = 1 }, [72] = { name = "Before" } },
  Npc = { [80] = { name = "Gorn", friendlyToFaction = "H", spawns = { [14] = { { 45.2, 12.6 } } } } }, Object = {} }
GetLibQuestieDB = function(c, n) assert(c == 6 and n == "SoT"); local o = {} for k, rows in pairs(DB) do o[k] = { Get = function(id, f) return rows[id] and rows[id][f] end } end return o end
QuestieLoader = { ImportModule = function() return { GetUiMapIdByAreaId = function(_, a) return a == 14 and 1411 end } end }
loadDetails(); D = SoT.details; T.rows[1].scripts.OnClick(T.rows[1])
local got = {} for i, l in ipairs(D.lines) do got[i] = l.label.text .. ":" .. l.text.text end got = table.concat(got, "~")
assert(#D.lines == 4 and got:find("Quest:.*Ring Quest.*quest log.*Starts:Gorn.*Durotar.* 45, 12.*Vendor:Gorn") and not got:find("Human"), got)
GameTooltip.lines = {}; D.lines[2].scripts.OnEnter(D.lines[2]); assert(table.concat(GameTooltip.lines, "|"):find("Ring Quest.*Level 60.*First: Before"))
local opened; OpenWorldMap = function(m) opened = m end; D.lines[3].scripts.OnClick(D.lines[3]); assert(opened == 1411)
W:Refresh(); D.frame:Hide()
-- a token's line has the token's own tooltip
local shown; GameTooltip.SetItemByID = function(_, id) shown = id end
D:Toggle({ id = 4242, name = "Helm", token = "Tok" }); assert(D.lines[1].label.text == "Token" and D.lines[1].data.item == 6); D.lines[1].scripts.OnEnter(D.lines[1]); assert(shown == 6)
D:Toggle({ id = 4243, name = "Other", token = "Tok" }); assert(D.lines[1].text.text == "Tok" and not D.lines[1].data.item)
-- what you wear: only with Shift, also when the game shows it by itself
GameTooltip:Show(); ShoppingTooltip1:Show(); T.rows[1].scripts.OnEnter(T.rows[1]); assert(not ShoppingTooltip1.visible)
shiftDown = true; W.CompareOnShift(T.rows[1]); assert(ShoppingTooltip1.visible)
shiftDown = false; W.CompareOnShift(T.rows[1]); assert(not ShoppingTooltip1.visible)
GameTooltip:SetOwner(D); ShoppingTooltip1:Show(); W.CompareOnShift(T.rows[1]); assert(ShoppingTooltip1.visible)  -- someone else's tooltip
D.frame:Hide(); GameTooltip.SetItemByID = nil; IsModifiedClick = shift

SoT.commands.bis("hun")
assert(T.list.class == "Hunter" and not T.rows[2].visible and T.rows[1].status.text == "")
T.classButtons[2].scripts.OnClick(T.classButtons[2]); assert(T.list.spec == "Arms")
T.listButtons[2].scripts.OnClick(T.listButtons[2]); assert(T.list.spec == "Fury")
W.frame.scripts.OnEvent(); runTimers()
-- my character
SoT_WebData.myEpgp = { ["Me Self"] = { ep = 640, gp = 180, pr = 2.29 } }
SoT_WebData.myLoot = { { character = "Me Self", id = 5, name = "Ring", at = clock }, { character = "Alt Self", name = "Old" } }
SoTDB.chars = { characters = { ["Me Self"] = { updatedAt = clock - 90 } } }
SoT.commands.me()
assert(Me.name.text == "|cffc69b6dMe Self|r" and Me.slots[2].enchant.text.text:find("Ench"))
assert(Me.bisTitle.text:find("InnerRage.*|t BiS %- Fury: 1 of 2$") and Me.bar.value == 1, Me.bisTitle.text)
assert(Me.slots[1].side.text:find("In bank") and Me.slots[2].name.text:find("Helm") and Me.slots[2].side.text == "Vendor" and not Me.slots[3].visible)
-- enchants: the helm's slot has one, then not, then nothing worn
assert(Me.slots[2].enchant.text.text == W.CHECK .. " Ench" and Me.slots[2].enchant.visible and not Me.slots[1].enchant.visible)
local function hover() GameTooltip.lines = {} Me.slots[2].enchant.scripts.OnEnter(Me.slots[2].enchant) return table.concat(GameTooltip.lines, "|") end
assert(hover() == "On the list: Ench|You have: +8 Agility", hover())
SoT.ENCHANTS = { Ench = { 7, 8 } }; W:Refresh()     -- 2543 isn't the list's
assert(Me.slots[2].enchant.text.text == W.OTHER .. " Ench" and hover() == "On the list: Ench|You have another one: +8 Agility", hover())
SoT.ENCHANTS.Ench[2] = 2543; W:Refresh(); assert(Me.slots[2].enchant.text.text == W.CHECK .. " Ench" and hover():find("You have: "))
SoT.ENCHANTS = nil
worn[1] = "|Hitem:9::0|h"; W:Refresh()
assert(Me.slots[2].enchant.text.text == W.CROSS .. " Ench" and hover():find("isn't enchanted"))
worn[1] = nil; assert(hover():find("Nothing worn"))
-- Guild | Wowhead
SoT_WebData.bisLists[1].tree = "Arms"; SoT_WebData.bisLists[2].tree = "Fury"
SoT.commands.bis("warr"); T:Select(SoT_WebData.bisLists[2])
T.sourceButtons[2].scripts.OnClick(); assert(T.empty.visible and T.header.text == "" and not T.rows[1].visible)
T.sourceButtons[1].scripts.OnClick(); assert(T.list.spec == "Fury" and not T.phase.visible)
-- the guild's phases: the newest is the character's, the one before to look at
do
  local L = SoT_WebData.bisLists; for _, l in ipairs(L) do l.phase = 1 end
  table.insert(L, 1, { phase = 0, class = "Warrior", spec = "Fury", items = { { id = 8, slot = "Main Hand", key = "mainHand", name = "Axe" } } })
  T.list = nil; T:Refresh(); assert(T.list == L[3] and T.phase.visible and T.phase.text == "Phase 1" and T.header.text:find("your list") and #T.listButtons == 2)
  local radios = T.phase:Open(); assert(#radios == 2 and radios[1].on); radios[2].pick()
  assert(T.list == L[1] and T.phase.text == "Pre-raid" and not T.header.text:find("your list") and SoT.bis:MyList() == L[3])
  T.phase:Open()[1].pick(); assert(T.list == L[3] and SoTDB.bisPhase == nil)
  table.remove(L, 1); for _, l in ipairs(L) do l.phase = nil end; T.list = nil; T:Refresh()
end
local many = {} for i = 1, 24 do many[i] = { id = 100 + i, rank = "Good" } end
SoT_WebData.guideItems = { [5] = { name = "Ring", source = "Boss" }, [8] = { name = "Axe" } } for i = 1, 24 do SoT_WebData.guideItems[100 + i] = { name = "Alt " .. i, source = "Boss" } end
SoT_WebData.guideLists = { { source = "wowhead", phase = 0, class = "Warrior", spec = "Arms", tree = "Arms", items = {} },
  { source = "wowhead", phase = 1, class = "Warrior", spec = "Fury", tree = "Fury", items = { { id = 5, slot = "Ring", rank = "BiS", alts = many } } },
  { source = "wowhead", phase = 0, class = "Warrior", spec = "Fury", tree = "Fury", items = { { id = 8, slot = "Main Hand", key = "mainHand" } } },
  { source = "wowforever", phase = 0, class = "Warrior", spec = "Fury", tree = "Fury", items = { { id = 5, slot = "Ring" } } } }
T.list = { class = "Warrior", spec = "Fury 2H", tree = "Fury" }
T.sourceButtons[2].scripts.OnClick()
assert(T.list == SoT_WebData.guideLists[2] and not T.header.text:find("your list"))
assert(T.rows[1].enchant.text == "" and T.rows[1].moreAlts.text == "+4" and #T.rows[1].alts == 20 and T.rows[1].alts[20].item.id == 120 and not T.rows[2].visible)
GameTooltip.lines = {}; T.rows[1].scripts.OnEnter(T.rows[1])
assert(#GameTooltip.lines == 30 and GameTooltip.lines[5]:find("Alt 1|r.*Good.*Boss") and GameTooltip.lines[28]:find("Alt 24"), table.concat(GameTooltip.lines, "~"))
GameTooltip.lines = {}; T.rows[1].alts[2].scripts.OnEnter(T.rows[1].alts[2])
assert(table.concat(GameTooltip.lines, "~") == "From: Boss~Rank: Good~Click: how to get it")
for i = 1, 3 do many[#many] = nil end; W:Refresh()
assert(T.rows[1].alts[21].visible and T.rows[1].moreAlts.text == "")
-- the phase: a menu of what the spec has, kept for the next source
assert(T.phase.visible and T.phase.text == "Phase 1"); local radios = T.phase:Open()
assert(#radios == 2 and radios[1].t == "Phase 1" and radios[1].on and radios[2].t == "Pre-raid" and not radios[2].on)
radios[2].pick(); assert(T.list == SoT_WebData.guideLists[3] and T.phase.text:find("^Pre%-raid") and T.rows[1].item.name == "Axe" and #T.listButtons == 2)
assert(SoTDB.bisPhase == 0); radios[1].pick(); assert(SoTDB.bisPhase == nil and T.list == SoT_WebData.guideLists[2])
SoTDB.bisPhase = 1; T.sourceButtons[4].scripts.OnClick(); assert(T.list == SoT_WebData.guideLists[4] and T.phase.text:find("^Pre%-raid"))  -- no Phase 1 there
T.sourceButtons[3].scripts.OnClick(); assert(T.empty.visible and T.empty.text:find("ForeverBiS.net") and not T.phase.visible); SoTDB.bisPhase = nil
T:OpenOwn(); assert(not T.rows[1].alts[1].visible); assert(T.source == "bisLists" and T.list.spec == "Fury" and T.header.text:find("your list"))
-- Mine: empty, filled by name, ID, link and drag; the newer edit wins
local Own = SoT.own
SoT_WebData.bisLists[2].items[1].key = "ring"; SoT_WebData.bisLists[2].items[2].key = "head"
local function open() return T:OwnList().uid end
assert(#Own:Lists() == 0 and Own:List() == nil and Own:Export() == nil and T.copy.visible)
T.sourceButtons[5].scripts.OnClick()
assert(T.source == "mine" and T.entry.visible and not T.classButtons[1].visible and not T.copy.visible)
assert(T.header.text:find("^No list of your own") and T.ownButtons[1].text == "+ New list" and not T.delete.visible)
assert(#T.rows >= 17 and T.rows[17].visible and T.rows[1].name.text:find("Empty") and not T.rows[1].remove.visible)
T.input.text = "hel"; T.input.scripts.OnTextChanged()
assert(T.resultBox.visible and T.results[1].item.id == 6 and not T.results[2].visible)
T.input.scripts.OnEnterPressed()
assert(#Own:Lists() == 1 and T.header.text:find("^My list") and T.ownButtons[1].text == "My list" and T.delete.visible)  -- made by the first item
assert(T.rows[1].name.text:find("Helm") and T.rows[1].enchant.text:find("Ench") and T.rows[1].remove.visible and not T.resultBox.visible)
-- an icon's ID: the listed items with it, else why there is none
local icons = C_Item.GetItemIconByID; C_Item.GetItemIconByID = function(id) return id == 6 and 7699250 or nil end
T.input.text = "7699250"; T.input.scripts.OnTextChanged(); assert(T.results[1].item.id == 6 and not T.results[2].visible and T.noResult.text == "")
T.input.text = "7699251"; T.input.scripts.OnTextChanged(); assert(T.resultBox.visible and not T.results[1].visible and T.noResult.text:find("Icon ID"))
T.input.text = "5"; T.input.scripts.OnTextChanged(); assert(T.results[1].item.id == 5 and T.noResult.text == "")
T.input.text = ""; T.input.scripts.OnTextChanged(); assert(not T.resultBox.visible); C_Item.GetItemIconByID = icons
cursor = 5; T.rows[4].scripts.OnReceiveDrag(T.rows[4]); assert(cursor == nil and T.rows[11].item.id == 5)  -- a ring dropped on the cloak
ChatFrameUtil.InsertLink("|Hitem:5|h"); assert(T.rows[12].item.id == 5)                                  -- the second ring
T.rows[16].onPick(T.rows[16]); assert(T.slot == "offHand" and T.rows[16].picked.visible)
T:AddItem(7); assert(T.rows[16].item.id == 7 and T.slot == nil and not T.rows[15].item)                  -- a two-hander where picked
local n = #said; T:AddItem(9); assert(#said == n + 1); T:AddItem(12345); assert(#said == n + 2)
assert(T.header.text:find("2 of 4"), T.header.text)                                                       -- 5 is in the bags
assert(tip(6)[1] == "On your list My list: you need it")
T.rows[16].remove.scripts = T.rows[16].remove.scripts; T.rows[16].remove.scripts.OnClick()
assert(not T.rows[16].item)
SoTDB.chars = { characters = { ["Me Self"] = {} } }
Own:Set(open(), "offHand", 8, "Axe")
local lists = SoTDB.chars.characters["Me Self"].ownBisLists; local out = lists[1].slots
assert(#lists == 1 and lists[1].name == "My list" and lists[1].uid:find("^g%x+$") and #lists[1].uid == 13)
assert(#out == 4 and out[1].slot == "head" and out[1].itemId == 6 and out[4].slot == "offHand" and out[4].itemId == 8 and out[4].name == "Axe")
Own:Set(open(), "offHand"); out = SoTDB.chars.characters["Me Self"].ownBisLists[1].slots; assert(#out == 4 and out[4].itemId == 0)
SoT_WebData.myOwnLists = { ["Me Self"] = { { uid = open(), name = "My list", made = clock, at = 1, slots = { offHand = { id = 8, name = "Axe", at = clock + 50, status = "token" }, head = { id = 5, at = 1 } } } } }
T:Refresh(); assert(T.rows[16].item.id == 8 and T.rows[16].status.text:find("Token") and T.rows[1].item.id == 6)
Own:Set(open(), "offHand"); assert(not Own:Slots(open())[16].id)                                                        -- after the website's, its clock ahead
-- My character goes by it, with the way back to the guild's
SoT.commands.me(); assert(Me.ownId == open() and Me.bisTitle.text == "BiS - My list: 2 of 3" and Me.pick.visible and Me.pick.text == "My list", Me.bisTitle.text)
-- a refresh doesn't hide what is under the mouse, and waits for a click to end
for _, f in ipairs({ Me.slots[1], T.classButtons[1] }) do f.Hide = function() error("hidden by a refresh") end end
W:Refresh(); T.source, T.list = "bisLists", nil; W:Show("bis"); W:Refresh(); Me.slots[1].Hide, T.classButtons[1].Hide = nil, nil
timers = {}; mouseDown = true;
W.frame.scripts.OnEvent(W.frame); local ran, real = 0, W.Refresh; W.Refresh = function() ran = ran + 1 end
timers[1][2](); assert(ran == 0 and #timers == 2); mouseDown = false; timers[2][2](); assert(ran == 1 and #timers == 2); W.Refresh = real
SoT.commands.me()
-- the other gear for a slot: bags now, the bank as last seen open
do
  LOCS[30], LOCS[31], LOCS[32] = "INVTYPE_HEAD", "INVTYPE_HEAD", "INVTYPE_FINGER"
  local bagsNow, bankNow = { { itemID = 30, quality = 3 }, { itemID = 31, quality = 1 } }, { { itemID = 31, quality = 4 }, { itemID = 32, quality = 2 } }
  local slots, info = C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo
  Enum = Enum or {}; Enum.BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_2 = 7 }
  C_Container.GetContainerNumSlots = function(b) return (b == 0 or b == 7) and 2 or 0 end
  C_Container.GetContainerItemInfo = function(b, s) return b == 0 and bagsNow[s] or b == 7 and bankNow[s] or nil end
  C_Item.GetDetailedItemLevelInfo = function(id) return tonumber(id) or tonumber(id:match("item:(%d+)")) end
  local g = Own:Gear(); assert(#g.head == 1 and g.head[1].id == 30 and not g.ring)
  bankFrame.scripts.OnEvent(bankFrame, "BAG_UPDATE_DELAYED"); assert(not SoTDB.bankGear)
  bankFrame.scripts.OnEvent(bankFrame, "BANKFRAME_OPENED"); bankFrame.scripts.OnEvent(bankFrame, "BANKFRAME_CLOSED"); bankNow = {}
  bankFrame.scripts.OnEvent(bankFrame, "BAG_UPDATE_DELAYED")
  g = Own:Gear(); assert(#g.head == 2 and g.head[1].id == 31 and g.head[1].where == "bank" and g.head[2].where == "bags" and #g.ring == 1)
  W:Refresh(); local head; for _, r in ipairs(Me.slots) do if r.item and r.item.key == "head" then head = r end end
  assert(head.gear[1].item.id == 31 and head.gear[1].have == "bank" and head.gear[2].have == "bags" and head.moreGear.text == "")
  local was = worn[1]; worn[1] = "|Hitem:30:0|h"; bagsNow = {}; g = Own:Gear(); W:Refresh()
  assert(#g.head == 2 and g.head[2].id == 30 and g.head[2].where == "equipped" and head.gear[2].item.id == 30 and head.gear[2].have == "equipped")
  LOCS[33] = "INVTYPE_WEAPON"; worn[17] = "|Hitem:33:0|h"; g = Own:Gear(); assert(#g.offHand == 1 and not g.mainHand); worn[17], worn[1], LOCS[33] = nil, was, nil
  bagsNow = {}; SoTDB.bankGear = nil; W:Refresh(); assert(not head.gear[1].visible)
  C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, LOCS[30], LOCS[31], LOCS[32] = slots, info, nil, nil, nil
end
-- what is missing, by raid
do
  local lists, mine, whole = SoT_WebData.bisLists, SoT_WebData.myBis, SoTDB.meList
  SoTDB.meList = "main"
  SoT_WebData.myBis = { ["Me Self"] = { spec = "Fury", items = { [5] = "missing", [60] = "missing", [61] = "missing", [62] = "missing", [63] = "missing", [64] = "token" } } }
  local items = { { id = 5, slot = "Ring", name = "Ring", zone = "Deep (10)" }, { id = 60, slot = "Head", name = "Quest", source = "Quest" }, { id = 61, slot = "Neck", name = "A", source = "Boss", zone = "Deep (10)" },
    { id = 62, slot = "Back", name = "B", source = "Boss", zone = "Hill (20)" }, { id = 63, slot = "Legs", name = "C", source = "Chief - Hill" }, { id = 64, slot = "Feet", name = "D", zone = "Hill (20)" } }
  SoT_WebData.bisLists = { { class = "Warrior", spec = "Fury", items = items } }
  W:Refresh(); assert(Me.order.text == "By raid" and Me.slots[6].item and not Me.places[1])
  Me.order.scripts.OnClick()
  assert(Me.order.text == "By slot" and Me.places[1].text:find("^Hill %(20%).*2|r$") and Me.places[2].text:find("^Deep %(10%).*1|r$") and Me.places[3].text:find("^Elsewhere.*1|r$"), Me.places[1].text)
  assert(Me.slots[1].item.id == 62 and Me.slots[2].item.id == 63 and Me.slots[3].item.id == 61 and Me.slots[4].item.id == 60 and not Me.slots[5].item)
  Me.order.scripts.OnClick(); assert(not Me.places[1].visible and Me.slots[1].item.id == 5 and SoTDB.meByRaid == nil)
  SoT_WebData.bisLists, SoT_WebData.myBis, SoTDB.meList = lists, mine, whole; W:Refresh()
end
local picks = Me.pick:Open(); assert(#picks == 2 and picks[1].t == "Guild" and not picks[1].on and picks[2].t == "My list" and picks[2].on)
picks[1].pick(); assert(not Me.ownId and Me.bisTitle.text:find("Fury") and Me.pick.text == "Guild")
picks[2].pick(); assert(Me.ownId); Me.whole.scripts.OnClick(); assert(W.current == "bis" and T.source == "mine"); W:Show("me")
assert(W.buttons.me.active and not W.buttons.bis.active)
-- copying makes another list
T:OpenOwn(); assert(T.source == "bisLists" and T.copy.visible and not T.rows[1].remove.visible and not T.delete.visible and not T.ownButtons[1].visible)
T.copy.scripts.OnClick(); assert(T.source == "mine" and T.header.text:find("^Fury") and #Own:Lists() == 2)
local fury = open()
local slots, filled = Own:Slots(fury); assert(filled == 2 and slots[1].id == 6 and slots[11].id == 5 and not slots[12].id)
assert(tip(6)[1] == "On your lists My list, Fury: you need it", tip(6)[1])
T:SetSource("wowhead"); T.list.items[1].key = "ring"; T:Refresh(); T.copy.scripts.OnClick(); assert(T.header.text:find("^Fury %(Wowhead%)") and #Own:Lists() == 3)
-- right-click, Add to: a line a list, what it replaces, a new one
local menu
MenuUtil = { CreateContextMenu = function(_, fill)
  menu = {}
  local node; function node(out) return { CreateTitle = function(_, t) menu.title = t end, CreateButton = function(_, t, f)
    local b = node({}); b.text, b.click, b.on, b.SetEnabled = t, f, true, function(self, v) self.on = v end; out[#out + 1] = b; b.sub = b.out; return b end, out = out } end
  fill(nil, node(menu)) end }
local function right(id) local r = T.rows[1]; r.item = { id = id, name = "Thing" }; r.scripts.OnClick(r, "RightButton") assert(table.remove(menu, 1).text == "How to get it") if menu[1].text == "Add to" then assert(#menu == 1 and not menu[1].click) local title = menu.title; menu = menu[1].sub; menu.title = title end local t = {} for i, b in ipairs(menu) do t[i] = (b.on and "" or "-") .. b.text end return table.concat(t, "~") end
local count = #Own:Lists(); assert(count == 3)
local texts = right(6); assert(menu.title:find("Thing") and texts == "-My list (already on it)~-Fury (already on it)~Fury (Wowhead)~New list", texts)
menu[3].click(); assert(select(2, Own:Slots(Own:Lists()[3].uid)) == 2 and said[#said]:find("is on Fury %(Wowhead%) now"))
menu[4].click(); assert(#Own:Lists() == 4 and Own:Lists()[4].name == "My list 2" and Own:Slots(Own:Lists()[4].uid)[1].id == 6)
Own:Delete(Own:Lists()[4].uid)
assert(right(999) == "-Can't be worn in a BiS slot")
LOCS[20] = "INVTYPE_HEAD"; texts = right(20); assert(texts:find("^My list |cff888888instead of|r .*Helm"), texts)
LOCS[21], LOCS[22] = "INVTYPE_FINGER", "INVTYPE_FINGER"
right(21); assert(#menu == 5, #menu)                 -- My list has two rings on: either can go
local third = Own:Create("Rings", { ring1 = { id = 5, name = "R" } }); right(21)
menu[5].click(); local s3 = Own:Slots(third); assert(s3[11].id == 5 and s3[12].id == 21)  -- the empty one
right(22); assert(#menu == 7); menu[6].click(); assert(Own:Slots(third)[12].id == 22)
Own:Delete(third); SoTDB.ownLists["Me Self"][third] = nil; T:Refresh()
-- rename: Enter saves, Esc doesn't; a name has no "|"
T:PickOwn(fury); T.rename.scripts.OnClick(); assert(T.nameBox.visible and not T.header.visible and T.nameBox.text == "Fury")
T.nameBox.text = "x"; T.nameBox.scripts.OnEscapePressed(); assert(T.header.visible and T.header.text:find("^Fury"))
T.rename.scripts.OnClick(); T.nameBox.text = " Pv|cffP  "; T.nameBox.scripts.OnEnterPressed(); assert(T.header.text:find("^PvcffP") and Own:Get(fury).name == "PvcffP" and T.ownButtons[2].text == "PvcffP")
T.duplicate.scripts.OnClick(); assert(T.header.text:find("^PvcffP 2") and select(2, Own:Slots(open())) == 2)
local long = string.rep("\195\169", 40); Own:Rename(open(), long); assert(Own:Get(open()).name == string.rep("\195\169", 30))
T.duplicate.scripts.OnClick(); assert(Own:Get(open()).name == string.rep("\195\169", 27) .. " 2")
-- the website's newer name, its own list, its delete
local web = SoT_WebData.myOwnLists["Me Self"]
web[2] = { uid = fury, name = "From web", made = 1, at = clock + 9, slots = {} }; web[3] = { uid = "wabc123", name = "Web made", made = clock + 99, at = clock, slots = { head = { id = 6, name = "Helm", at = clock, status = "token" } } }
assert(Own:Get(fury).name == "From web" and Own:Lists()[1].uid == fury and Own:Get("wabc123"))
Own:Rename(fury, "Back"); assert(Own:Get(fury).name == "Back" and SoTDB.ownLists["Me Self"][fury].at == clock + 10)
Own:Set("wabc123", "neck", 5, "N"); assert(select(2, Own:Slots("wabc123")) == 2 and Own:Slots("wabc123")[1].status == "token")
web[2] = { uid = fury, deleted = true }; assert(not Own:Get(fury)); Own:Export(); assert(SoTDB.ownLists["Me Self"][fury] == nil)
-- delete here: the second click; told to the website
T:PickOwn("wabc123"); T.delete.scripts.OnClick(); assert(T.delete.text == "Really delete?" and Own:Get("wabc123"))
T.delete.scripts.OnClick(); assert(not Own:Get("wabc123") and T.delete.text == "Delete")
local ex = SoTDB.chars.characters["Me Self"].ownBisLists; assert(ex[#ex].uid == "wabc123" and ex[#ex].deleted)
SoTDB.ownLists["Me Self"]["gold"] = { deleted = true, at = clock - 31 * 86400 }; Own:Export(); assert(SoTDB.ownLists["Me Self"]["gold"] == nil and SoTDB.ownLists["Me Self"]["wabc123"])
-- ten at most
while #Own:Lists() < 9 do assert(Own:Create("New list")) end
T:NewOwn(); assert(#Own:Lists() == 10 and T.nameBox.visible and T.ownButtons[10].visible and (not T.ownButtons[11] or not T.ownButtons[11].visible))
n = #said; T.duplicate.scripts.OnClick(); T:NewOwn(); assert(#Own:Lists() == 10 and #said == n + 2 and said[#said]:find("10 lists"))
W:Show("me"); W:Show("bis")
-- made before 1.12.0
SoTDB.ownLists, SoT_WebData.myOwnLists = nil, nil; SoTDB.ownBis = { ["Me Self"] = { head = { id = 6, name = "Helm", at = 5 }, neck = { id = 0, at = 6 } } }
assert(#Own:Lists() == 1 and Own:Lists()[1].name == "My list" and Own:Slots(Own:Lists()[1].uid)[1].id == 6 and not SoTDB.ownBis["Me Self"])
T:SetSource("bisLists"); T:SetSource("mine"); SoT.commands.bis("hun"); assert(T.source == "bisLists" and T.list.class == "Hunter")
SoT_WebData.bisLists[1].items[1].key = nil; assert(Own:Copy(SoT_WebData.bisLists[1]) == nil)
SoTDB.ownBis, SoTDB.ownLists, SoTDB.meList, SoTDB.chars = nil, nil, nil, { characters = {} }
T:Select(SoT_WebData.bisLists[2])
-- the item itself before what is worn: in the bags (another spec's), in the bank
local B = SoT.bis
worn[1] = "|Hitem:9:2543:0|h"; bags[6] = 1
local st, tx, bg = B:WornEnchant("Head", 6); assert(st == "bank" and W.EnchantMark({ id = 6, slot = "Head", enchant = "E" }) == "")
bagLinks = { nil, "|Hitem:6:77|h" }; st, tx, bg = B:WornEnchant("Head", 6); assert(st == "enchanted" and tx == "+30 Spell" and bg)
bagLinks = { nil, "|Hitem:6::|h" }; assert(B:WornEnchant("Head", 6) == "none")
worn[1] = "|Hitem:6:2543:0|h"; st, tx, bg = B:WornEnchant("Head", 6); assert(tx == "+8 Agility" and not bg)
local e = W.ItemRow(nil, 20, 22, 1); local function mark() W.FillItem(e, { id = 6 }); GameTooltip.lines = {}; e.scripts.OnEnter(e); return (e.have or "no") .. " " .. GameTooltip.lines[1] end
assert(mark():find("^equipped .*Equipped") and e.edges[4].visible and e.check.visible)
assert(B.Where(6) == "equipped" and W.HasText(6):find("Equipped")); worn[1] = nil; assert(B.Where(6) == "bags" and mark():find("^bags .*In bags") and not e.check.visible); bagLinks = nil; assert(mark():find("^bank .*In bank")); W.FillItem(e, { id = 999 }); assert(not e.have and not e.edges[1].visible)
 assert(B.Where(6) == "bank" and B.Where(999) == nil and W.HasText(999):find("Not on you"))
-- another spec's list: what the character has of it
T:Select(SoT_WebData.bisLists[1]); assert(T.list.spec == "Arms" and T.header.text:find("1 of 1|r") and T.rows[1].status.text:find("In bank"), T.header.text)
T:Select(SoT_WebData.bisLists[2]); assert(T.header.text:find("2 of 2, your list"))
-- for the website: only list items, tokens too
bags[7], bags[99] = 1, 1; SoT_WebData.bis[7] = { { class = "Warrior", spec = "Fury", piece = "P" } }; SoT_WebData.bis[99] = { { class = "Hunter" } }
assert(table.concat(Own:Has("Me Self"), ",") == "5,6,7")
bags[7], bags[99], bags[6], bagLinks, SoT_WebData.bis[7], SoT_WebData.bis[99] = nil, nil, nil, nil, nil, nil
W:Show("me"); assert(not Me.pick.visible)
W:Show("bis"); T:Select(SoT_WebData.bisLists[2])
-- icons: every list of the website has a spec icon
assert(T.classButtons[2].text:find("^|A:classicon%-warrior:14:14|a ") and not T.classButtons[1].text:find("|A"))
assert(T.listButtons[2].text:find("InnerRage") and T.header.text:find("InnerRage"))
for class, specs in pairs(LISTS) do for _, spec in ipairs(specs) do assert(SoT.bis.SpecIcon(class, spec, 14) ~= "", class .. spec) end end
-- raids
SoT_WebData.raids = { { title = "Hyjal", instance = "Hyjal Summit", startsAt = clock + 3600, coming = 23, answer = "late", character = "Me Self" }, { title = "Onyxia", startsAt = clock + 9e5 } }
SoT_WebData.raid = { title = "Hyjal", startsAt = clock + 3600, signups = {
  { name = "Blue Black", class = "Warrior", role = "Tank", answer = "signed", coming = true }, { name = "Red Off", class = "Priest", role = "Healer", answer = "late", coming = true },
  { name = "Me Self", role = "Damage", answer = "signed", coming = true }, { name = "Nope One", answer = "absence", coming = false } } }
SoT.commands.guild()
assert(R.coming[1][3].text == "23 coming" and R.coming[1][4].text:find("late"))
assert(R.coming[2][4].text:find("no answer yet") and R.coming[3][1].text == "")
-- the Guild tab: its left side, and the signups open by themselves on the right
assert(R.standing[1].value.text == "|cff4de64d640|r" and R.standing[3].value.text == "|cffffd1002.29|r" and R.standingText.text == "", R.standing[3].value.text)
assert(R.loot[2].side.text == "  Alt Self" and not R.loot[3].visible and not R.lootText.visible)
SoTDB.chars = { characters = { ["Me Self"] = { updatedAt = clock - 90 } } }; W:Refresh(); assert(R.saved.text:find("^Saved 1 min ago"), R.saved.text)
assert(R.viewTitle.text:find("^Signed up: Hyjal") and R.invite.visible)
local function side(key) local t = {} for i, l in ipairs(R.lines) do if l.visible then t[#t + 1] = l[key].text end end return table.concat(t, "~") end
assert(side("left"):find("Tanks %(1%).*Blue Black.*~~.*Healers %(1%).*Red Off.*late.*offline"), side("left"))
assert(side("right"):find("Damage %(1%).*here.*Not coming.*Nope One.*absence"), side("right"))
-- the EPGP history: an alt's is its main's
R.buttons.history.scripts.OnClick(); assert(R.viewText.text == "Not here yet: SoT Companion brings it from the website." and side("a") == "" and not R.invite.visible)
SoT_WebData.myEpgp["Me Self"].of = "Main One"
SoT_WebData.epgpHistory = { ["Main One"] = { { at = clock, gp = 40, id = 5, name = "Ring", reason = "Won" }, { at = clock, ep = 10, reason = "Kill", boss = "Onyxia" }, { at = clock, ep = -5, gp = -4, reason = "10 % decay" } } }
W:Refresh(); assert(R.viewTitle.text == "EPGP history: Main One" and R.viewText.text == "" and side("b") == "|cffff8c33+40 GP|r~|cff4de64d+10 EP|r~|cffff4d4d-5 EP|r |cffff4d4d-4 GP|r", side("b"))
assert(R.lines[1].item.id == 5 and R.lines[1].icon.visible and not R.lines[2].item and not R.lines[2].icon.visible and side("text"):find("Onyxia.*Kill.*10 %% decay"), side("text"))
R.buttons.loot.scripts.OnClick(); assert(side("b") == "Me Self~Alt Self" and not R.lines[3].visible and R.lines[2].text.text == "Old")
-- settings
SoT.commands.settings()
assert(S.checks[2].checked and not S.checks[3])
S.checks[2].checked = false; S.checks[2].scripts.OnClick(S.checks[2]); assert(SoTDB.bisTooltip == false)
W:Refresh(); assert(not S.checks[2].checked)
SoT_OnAddonCompartmentClick(); assert(not W.frame:IsShown())
-- help: every section fills, a longer one's lines are hidden in a shorter one, no bar in a text
local H = W.tabs.help; W:Show("help")

local en, cs = H.page.texts.en(), H.page.texts.cs() -- Czech: the same sections, lines and commands
assert(#en == #cs)
for i, s in ipairs(en) do assert(#s.lines == #cs[i].lines, s.title)
  for j, l in ipairs(s.lines) do local c = cs[i].lines[j]
    assert(type(l) == type(c) and (type(l) ~= "table" or l[1] == c[1] and (l.head ~= nil) == (c.head ~= nil)), s.title .. j) end end
for i, section in ipairs(H.page.sections) do
  H.page.buttons[i].scripts.OnClick()
  local n = 0 for _, l in ipairs(H.page.lines) do if l.left.visible then n = n + 1 end end
  assert(n == #section.lines and n > 0 and H.page.content, section.title)
  for _, l in ipairs(section.lines) do for _, s in ipairs(type(l) == "table" and { l[1] or l.head, l[2] } or { l }) do
    assert(not s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):find("|"), s) end end
end
W:Toggle()
-- the minimap icon
SoTDB.minimap = nil
local icon = { reg = {} }
function icon:IsRegistered(n) return self.reg[n] ~= nil end
function icon:Register(n, o, db) self.reg[n] = { o, db } end
function icon:Show() self.shown = true end
function icon:Hide() self.shown = false end
function LibStub(n) return n == "LibDBIcon-1.0" and icon or { NewDataObject = function(_, _, o) return o end } end
SoT.minimap:Create(); SoT.minimap:Create()
local o, db = icon.reg.SoT[1], icon.reg.SoT[2]
assert(db == SoTDB.minimap and SoT.minimap:Shown())
o.OnClick(nil, "LeftButton"); assert(W.frame:IsShown()); o.OnClick(nil, "LeftButton"); assert(not W.frame:IsShown())
o.OnClick(nil, "RightButton"); assert(W.current == "settings" and S.checks[1].checked)
S.checks[1].checked = false; S.checks[1].scripts.OnClick(S.checks[1])
assert(db.hide == true and icon.shown == false and not SoT.minimap:Shown())
SoT.commands.minimap(); assert(icon.shown == true and db.hide == false)
SoT.OpenWindow = function() council = true end
o.OnClick(nil, "RightButton"); assert(council)
o.OnTooltipShow(GameTooltip)
''')
L.execute(r'''
-- In Czech: every tab again from the start, and the fonts.
local W = SoT.window
SoT.language, SoTDB.language, W.frame, W.current = "cs", "cs", nil, nil
for _, tab in pairs(W.tabs) do tab.page = nil end
for _, key in ipairs({ "me", "bis", "raids", "settings", "help" }) do W:Show(key) assert(W.panels[key].visible) end
assert(W.buttons.raids.label.text == "Guilda" and W.tabs.help.page.sections[1].title == "Začni tady")
for _, source in ipairs({ "wowhead", "mine", "bisLists" }) do W:Show("bis") W.tabs.bis:SetSource(source) end
assert(SoT.Date("%a %H", 0):find("^Čt "))
local FILE = "Interface\\AddOns\\SoT\\Media\\Nunito.ttf"
-- as the game: after SetFont, SetFontObject no longer changes the font
local function object(name, size) return { f = "Friz", s = size or 12, GetName = function() return name end, GetFont = function(t) return t.f, t.s, "" end,
  SetFont = function(t, f, s) t.f, t.s = f, s end, CopyFontObject = function(t, from) t.f, t.s = from.f, from.s end } end
function CreateFont(name) return object(name) end
local normal, large = object("GameFontNormal"), object("GameFontNormalLarge", 16)
GameFontNormal, GameFontNormalLarge = normal, large
local function text(font) return { o = font, red = 1, j = "LEFT", GetFontObject = function(t) return t.o end, SetFontObject = function(t, o) t.o, t.red = type(o) == "string" and _G[o] or o, 0 end,
  GetFont = function(t) if t.own then return t.own[1], t.own[2], "" end return t.o:GetFont() end, SetFont = function(t, f, s) t.own = { f, s } end,
  GetTextColor = function(t) return t.red, 0, 0, 1 end, SetTextColor = function(t, r) t.red = r end, GetJustifyH = function(t) return t.j end, SetJustifyH = function(t, j) t.j = j end,
  GetJustifyV = function() return "MIDDLE" end, SetJustifyV = function() end, IsObjectType = function(_, k) return k == "FontString" end } end
local function font(t) local f, s = t:GetFont() return f == FILE, s end
local label, inner = text(normal), text(large)
local button = { font = normal, IsObjectType = function(_, k) return k == "Button" end, GetRegions = function() return label end, GetChildren = function() end }
for _, state in ipairs({ "Normal", "Highlight", "Disabled" }) do
  button["Get" .. state .. "FontObject"] = function(b) return b.font end; button["Set" .. state .. "FontObject"] = function(b, f) b.font = f end end
local frame = { IsObjectType = function() return false end, GetRegions = function() return inner end, GetChildren = function() return button end }
local undo = {}
SoT.Fonts(frame, undo)
local isOurs, size = font(inner)
assert(font(label) and isOurs and size == 16 and label.red == 1 and button.font ~= normal and button.font.f == FILE and normal.f == "Friz")
local count = #undo; SoT.Fonts(frame, undo); assert(#undo == count)
SoT.FontsBack(undo); assert(label.o == normal and inner.o == large and not label.own and not inner.own and label.red == 1 and button.font == normal and #undo == 0)
label.own = { "Friz", 20 }; SoT.Fonts(frame, undo); assert(font(label)); SoT.FontsBack(undo); assert(label.own[1] == "Friz" and label.own[2] == 20)   -- had its own
-- a help line: a heading in one section, a text in the next
local line = text(normal)
SoT.SetFont(line, "GameFontNormalLarge"); isOurs, size = font(line); assert(isOurs and size == 16)
SoT.Fonts({ IsObjectType = function() return false end, GetRegions = function() return line end, GetChildren = function() end })
SoT.SetFont(line, "GameFontNormal"); isOurs, size = font(line); assert(isOurs and size == 12, size)
-- a menu's entries: the game's menus raise an error on SetFont itself
local row = text(normal); row.SetFont = function() error("disallowed") end
local init; local entry = { AddInitializer = function(_, f) init = f end }
SoT.MenuFonts({ EnumerateElementDescriptions = function() return ipairs({ entry }) end })
init({ fontString = row }); assert(font(row) and row.red == 1); local was = row.o; init({ fontString = row }); assert(row.o == was); init({})
''')
print('czech ok')
print('bis tooltip and member window ok')
