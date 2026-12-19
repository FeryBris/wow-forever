"""SoT_WebData features: SoT_EPGP Wants (BiS needs, wishlist, WoW Forever BiS),
SoT's BiS tooltip (Bis.lua) and /sotraid invite, with stubbed game APIs. Run from the game folder:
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

# --- /sotraid invite -------------------------------------------------------
L = runtime()
L.execute('SoT = { commands = {} }; SoTDB = { raid = { settings = { benchGroups = {} } } }')
load = L.eval('function(src, name) local f = assert(loadstring(src, name)); f("SoT", SoT) end')
L.execute('SoT.raid = {}')
for f in ['SoT/Raid/Util.lua', 'SoT/Raid/Invite.lua']:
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
''')
load = L.eval('function(src, name) local f = assert(loadstring(src, name)); f("SoT", SoT) end')
L.execute(r'''
-- Widgets: any method works; SetText, Show and scripts are kept.
shown = {}
local M = {}
function M:SetText(t) self.text = t end
function M:SetHeight(h) self.height = h end
function M:Show() self.visible = true end
function M:Hide() self.visible = false end
function M:SetShown(v) self.visible = v and true or false end
function M:IsShown() return self.visible end
function M:SetScript(e, f) self.scripts[e] = f end
function M:CreateFontString() return widget() end
function M:CreateTexture() return widget() end
function widget() return setmetatable({ scripts = {}, visible = true }, { __index = function(_, k) return M[k] or (k:match("^[A-Z]") and k ~= "TitleText" and k ~= "TitleContainer" and function() end) or nil end }) end
function CreateFrame() return widget() end
UIParent = widget(); UISpecialFrames = {}
GameTooltip = widget(); function GameTooltip:AddLine(t) self.lines = self.lines or {} table.insert(self.lines, t) end
C_Item.GetItemInfo = function(id) if id == 5 then return "Client Ring", "|Hitem:5|h", 4 end end
C_Item.GetItemIconByID = function() end
asked = {}; C_Item.RequestLoadItemDataByID = function(id) asked[#asked+1] = id end
ITEM_QUALITY_COLORS = { [4] = { hex = "|cffa335ee" } }
function IsModifiedClick() return true end
ChatFrameUtil = { InsertLink = function(l) linked = l end }
''')
for f in ['SoT/Raid/Util.lua', 'SoT/Bis.lua', 'SoT/BisWindow.lua']:
    load(open(A + f).read(), f)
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
SoT.commands.bis("off"); assert(#tip(5) == 0)
SoT.commands.bis("on"); assert(#tip(5) == 3)
assert(#tip(7) == 0)
-- the window
local W = SoT.bisWindow
SlashCmdList.SOTBIS("")                               -- no lists yet: the empty text
assert(W.frame:IsShown() and W.frame.empty.visible)
SlashCmdList.SOTBIS(""); assert(not W.frame:IsShown())
SoT_WebData.myBis = { ["Me Self"] = { spec = "Fury", items = { [5] = "missing", [6] = "missing" } } }
SoT_WebData.bisLists = {
  { class = "Warrior", spec = "Arms", items = { { id = 5, slot = "Ring", name = "Ring" } } },
  { class = "Warrior", spec = "Fury", items = { { id = 5, slot = "Ring", name = "Ring", source = "Boss", zone = "Raid" }, { id = 6, slot = "Head", name = "Helm", source = "Vendor", zone = "Vendor", token = "Tok", enchant = "Ench" } } },
  { class = "Hunter", spec = "Melee", items = { { id = 6, slot = "Head", name = "Helm" } } } }
SlashCmdList.SOTBIS("")
assert(W.list.spec == "Fury" and W.frame.header.text:find("your list"))
assert(not W.frame.empty.visible)
assert(W.rows[1].name.text == "|cffa335eeClient Ring|r" and W.rows[1].source.text == "Boss - Raid")
assert(W.rows[1].status.text:find("Have") and W.rows[2].status.text:find("Need"))   -- 5 is in the bags
assert(W.rows[2].source.text == "Vendor" and asked[1] == 6)
W.rows[2].scripts.OnEnter(W.rows[2])
assert(table.concat(GameTooltip.lines, "|") == "From: Vendor|Token: Tok|Enchant: Ench")
W.rows[1].scripts.OnClick(W.rows[1]); assert(linked == "|Hitem:5|h")
SoT.commands.bis("hun")
assert(W.list.class == "Hunter" and not W.rows[2].visible and W.rows[1].status.text == "")
W.classButtons[2].scripts.OnClick(W.classButtons[2]); assert(W.list.spec == "Arms")
W.listButtons[2].scripts.OnClick(W.listButtons[2]); assert(W.list.spec == "Fury")
W.frame.scripts.OnEvent(); runTimers()
''')
print('bis tooltip and window ok')
