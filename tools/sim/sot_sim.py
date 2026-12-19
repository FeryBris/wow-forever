import sys, os, json
from lupa import lua51
lua = lua51.LuaRuntime(unpack_returned_tuples=True)
A = sys.argv[1]
lua.execute(r'''
T = 1000000
inst = { name = "Tanaris", type = "none", id = 1 }
printed = {}
handlers = {}
function GetServerTime() return T end
function GetTime() return T end
function time() return T end
function date(fmt, t) return os.date(fmt, t or T) end
function GetInstanceInfo() return inst.name, inst.type, 1, "Normal", inst.type == "party" and 5 or 0, 0, false, inst.id end
function IsInRaid() return false end
function IsInGroup() return true end
function GetNumGroupMembers() return 2 end
function GetNumSubgroupMembers() return 1 end
function GetRaidRosterInfo() return nil end
local units = { player = "Blue", party1 = "Kelna" }
function UnitName(u) return units[u], nil end
realUnitName = UnitName
function UnitFullName(u) return units[u], "PvP-EU" end
function UnitClass(u) return "Warrior", "WARRIOR" end
function UnitIsConnected() return true end
function UnitLevel() return 60 end
function UnitRace() return "Orc", "Orc" end
function UnitSex() return 2 end
function GetGuildInfo() return "Stalkers of Time" end
function UnitIsGroupLeader() return true end
function GetRealmName() return "" end
function GetNormalizedRealmName() return "" end
function GetRealZoneText() return inst.name end
function issecretvalue() return false end
SoTEPGP_Announce = function(kind, text) printed[#printed+1] = "GUILD: " .. text end
print = function(s) printed[#printed+1] = "PRINT: " .. s end
C_Timer = { NewTicker = function() end, After = function(d, f) timers = timers or {}; table.insert(timers, f) end }
combat = false
function InCombatLockdown() return combat end
function GetTime() return T end
C_AddOns = { GetAddOnMetadata = function() return "0.8.0" end }
DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) printed[#printed+1] = "CHAT: " .. s end }
C_Item = { GetItemInfo = function() return nil end }
C_GuildInfo = { IsGuildOfficer = function() return officer end }
sent = {}; C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function(_, t, c) sent[#sent+1] = t .. c end, InChatMessagingLockdown = function() return lockdown end }
function UnitIsGroupAssistant() return false end
GetNumGuildMembers = function() return 0 end
GetGuildRosterInfo = function() return nil end
function CreateFrame()
  local f = {}
  function f:RegisterEvent(e) end
  function f:UnregisterEvent(e) end
  -- Events only: a button's OnClick isn't one.
  function f:SetScript(name, fn) if name == "OnEvent" then handlers[#handlers+1] = { f, fn } end end
  -- The members' window (its own simulation: web_data_sim.py): any widget call.
  function f:CreateTexture() return CreateFrame() end
  function f:CreateFontString() return CreateFrame() end
  function f:GetText() return "" end
  function f:IsShown() return false end
  return setmetatable(f, { __index = function(_, k) return type(k) == "string" and k:match("^%u%l+%u") and k ~= "TitleText" and k ~= "TitleContainer" and function() end
    or (k == "Show" or k == "Hide") and function() end or nil end })
end
UIParent, UISpecialFrames, GameTooltip = CreateFrame(), {}, CreateFrame()
function fire(event, ...) for _, h in ipairs(handlers) do h[2](h[1], event, ...) end end
ns = {}
logging = false; cvars = {}
function LoggingCombat(v) if v ~= nil then logging = v end return logging end
function GetCVar(k) return cvars[k] end
function SetCVar(k, v) cvars[k] = tostring(v) end
SlashCmdList = {}
''')
loader = lua.eval('function(src, name) local f, err = loadstring(src, name); if not f then error(err) end; f("SoT", ns) end')
for line in open(os.path.join(A, 'SoT.toc')):
    line = line.strip().replace('\\', '/')
    # WebData.lua is this PC's live data: web_data_sim.py has its own for that
    if line.endswith('.lua') and line != 'WebData.lua':
        loader(open(os.path.join(A, line), encoding='utf-8').read(), '@' + line)
# The council's raid recording (SoT_EPGP\\Raid), SoT_Guild's inspecting and SoT_Logs, as the game loads them after SoT.
alone = not lua.eval('SoT.commands.raid or SoT.commands.config or SoT.commands.inspect or SoT.raid.Tracker')
assert alone, 'SoT by itself records or inspects'
for line in ['SoT_EPGP/Raid/%s.lua' % f for f in ('Tracker', 'Known', 'Export', 'Options', 'Commands')] + ['SoT_Guild/Inspect.lua', 'SoT_Logs/Core.lua']:
    loader(open(os.path.join(A, '..', line), encoding='utf-8').read(), '@' + line)
assert lua.eval('SoT.commands.inspect ~= nil and #SoT.window.tabs.settings.options == 2 and #SoT.councilOptions == 1')
lua.execute(r'''
-- The game loads the saved data after the files: the old SoTRaid stub's, no SoT file yet.
SoTRaidDB = { raids = { old1 = { raidJson = '{"zone":"Old raid"}' } }, records = {}, settings = { minQuality = 3, benchGroups = { 8 } } }
SoTCharacterSyncDB = { json = "[]", characters = { Blue = { level = 60 } } }
fire("ADDON_LOADED", "SoT"); fire("ADDON_LOADED", "SoT_EPGP")
print("adopted: old raid kept=" .. tostring(SoTDB.raid.raids.old1 ~= nil) .. " minQuality=" .. tostring(SoTDB.raid.settings.minQuality)
  .. " chars json=" .. tostring(SoTDB.chars.json) .. " old raid global=" .. tostring(SoTRaidDB.movedToSoT ~= nil)
  .. " old chars global=" .. tostring(SoTCharacterSyncDB.movedToSoT ~= nil) .. " global SoT=" .. tostring(SoT == ns))
inst = { name = "Zul'Farrak", type = "party", id = 209 }
T = T + 10; fire("PLAYER_ENTERING_WORLD")
T = T + 60; fire("ENCOUNTER_START", 596, "Theka the Martyr", 1, 5)
T = T + 16; fire("ENCOUNTER_END", 596, "Theka the Martyr", 1, 5, 0)
T = T + 300; fire("ENCOUNTER_START", 596, "Theka the Martyr", 1, 5)
T = T + 74; fire("ENCOUNTER_END", 596, "Theka the Martyr", 1, 5, 1)
T = T + 600; fire("ENCOUNTER_START", 598, "Nekrum Gutchewer", 1, 5); fire("ENCOUNTER_START", 599, "Shadowpriest Sezz'ziz", 1, 5)
T = T + 35; fire("ENCOUNTER_END", 599, "Shadowpriest Sezz'ziz", 1, 5, 1)
T = T + 29; fire("ENCOUNTER_END", 598, "Nekrum Gutchewer", 1, 5, 1)
inst = { name = "Tanaris", type = "none", id = 1 }
T = T + 60; fire("ZONE_CHANGED_NEW_AREA")
T = T + 31*60; fire("ZONE_CHANGED_NEW_AREA")
''')
for p in lua.eval('printed').values(): print(p)
raids = lua.eval('SoTDB.raid.raids')
for k in raids.keys():
    if k == 'old1': continue
    data = json.loads(raids[k]['raidJson'])
    print('kind', data['kind'], 'instanceId', data['instanceId'], 'zone', data['zone'], 'kills', [b['name'] for b in data['bossKills']])
    for p in data['pulls']:
        print('  pull', p['name'], p['encounterId'], 'success', p['success'], 'secs', p['endUnix'] - p['startUnix'], 'players', p['players'])
print('current', lua.eval('SoTDB.raid.current'), 'logging', lua.eval('logging'), 'advanced', lua.eval('cvars.advancedCombatLogging'))
lua.execute(r'''
local t = SoT.raid.Options:Table()
local a = t.args
a.quality.set(nil, 3)
a.bench.set(nil, 8, false); a.bench.set(nil, 6, true)
print(string.format("quality=%s bench6=%s bench7=%s bench8=%s groups=%s",
  tostring(a.quality.get()), tostring(a.bench.get(nil, 6)), tostring(a.bench.get(nil, 7)),
  tostring(a.bench.get(nil, 8)), table.concat(SoTDB.raid.settings.benchGroups, ",")))
logging = false
inst = { name = "Zul'Farrak", type = "party", id = 209 }
fire("PLAYER_ENTERING_WORLD")
print("logging after re-enter: " .. tostring(logging))
''')
for p in list(lua.eval('printed').values())[-4:]: print(p)
lua.execute(r'''
printed = {}
SlashCmdList.SOT("")
SlashCmdList.SOT("raid")
SoT.OpenWindow = function(tab) printed[#printed+1] = "WINDOW " .. tostring(tab); return tab == nil or tab == "loot" end
SlashCmdList.SOT("loot")
SlashCmdList.SOT("")
SlashCmdList.SOT("nonsense"); assert(printed[#printed]:find("no such command: nonsense"), printed[#printed])
local saved = 0; SoT.chars.commands.export = function() saved = saved + 1 end; SoT.chars.commands.probe = function(r) saved = saved .. r end
SlashCmdList.SOT("export"); assert(saved == 1); SlashCmdList.SOT("probe x"); assert(saved == "1x")
SlashCmdList.SOT("status"); SlashCmdList.SOT("quests"); SlashCmdList.SOT("quest 12"); assert(printed[#printed]:find("quest 12"), printed[#printed])
SlashCmdList.SOT("raid bench"); SlashCmdList.SOT("raid quality 3"); assert(printed[#printed]:find("no such command: quality"), printed[#printed])
print("raid export version: " .. tostring(SoT.VERSION) .. " chars ns VERSION " .. tostring(SoT.chars.VERSION) .. " raid has EncodeJSON " .. tostring(SoT.raid.EncodeJSON ~= nil))
''')
for p in lua.eval('printed').values(): print(p)
# A guild raid, recorded by SoT_EPGP's part and exported into SoT's saved table.
lua.execute(r'''
local oldRaid, oldCount, oldRoster, oldGuild, oldInfo = IsInRaid, GetNumGroupMembers, GetRaidRosterInfo, GetNumGuildMembers, GetGuildRosterInfo
local names = { "Blue", "Kelna", "Third" }
IsInRaid = function() return true end
GetNumGroupMembers = function() return 3 end
GetRaidRosterInfo = function(i) if names[i] then return names[i], 0, 1, 60, "Warrior", "WARRIOR", "Hyjal Summit", true end end
GetNumGuildMembers = function() return 3 end
GetGuildRosterInfo = function(i) return names[i] end
fire("GUILD_ROSTER_UPDATE")
before = {}; for id in pairs(SoTDB.raid.raids) do before[id] = true end
inst = { name = "Hyjal Summit", type = "raid", id = 9001 }
logging = false
T = T + 10; fire("PLAYER_ENTERING_WORLD")
raidRecording = SoTDB.raid.current and SoTDB.raid.current.zone
raidLogging = logging
-- Is it recorded? We record: we answer, and never ask. Without a recorder: ask, then warn; an answer stops it.
local R, lead, tracker, current = SoT.raid.Recording, UnitIsGroupLeader, SoT.raid.Tracker, SoTDB.raid.current
local function warned() local n = 0 for _, p in ipairs(printed) do if p:find("nobody is recording") then n = n + 1 end end return n end
local function pass(s) T = T + s; R:Check() end
fire("CHAT_MSG_ADDON", "SoTRec", "?"); fire("CHAT_MSG_ADDON", "Other", "?")
pass(0); pass(60); pass(20); assert(#sent == 1 and sent[1] == "!RAID" and warned() == 0)
SoT.raid.Tracker, SoTDB.raid.current, UnitIsGroupLeader = nil, nil, function() return false end
fire("CHAT_MSG_ADDON", "SoTRec", "?"); pass(60); pass(20); assert(#sent == 1) -- a plain member: no answer, no question
officer, lockdown = true, true; pass(60); assert(#sent == 1); lockdown = false -- lockdown: waits
pass(15); assert(sent[2] == "?RAID"); fire("CHAT_MSG_ADDON", "SoTRec", "!"); pass(20); assert(warned() == 0)
pass(600); assert(#sent == 3); pass(5); assert(warned() == 0); pass(10); assert(warned() == 1); pass(60); assert(#sent == 3 and warned() == 1)
-- Lockdown between the question and the answer: no warning, asked again after.
pass(600); assert(#sent == 4); lockdown = true; pass(20); assert(warned() == 1); lockdown = false; pass(15); assert(#sent == 5)
fire("CHAT_MSG_ADDON", "SoTRec", "!")
-- A pug: one of three from the guild - never asked; two of three (the roster came late) - asked.
UnitName = function(u) local i = u:match("^raid(%d)$"); if i then return names[tonumber(i)] end return realUnitName(u) end
GetGuildRosterInfo = function(i) return i == 1 and "Blue" or nil end
pass(700); pass(700); assert(#sent == 5 and warned() == 1)
GetGuildRosterInfo = function(i) return i <= 2 and names[i] or nil end
pass(0); pass(60); assert(#sent == 6); fire("CHAT_MSG_ADDON", "SoTRec", "!")
UnitName = realUnitName; GetGuildRosterInfo = function(i) return names[i] end; SoT.raid.RefreshRosterNames()
SoT.raid.Tracker, SoTDB.raid.current, UnitIsGroupLeader, officer = tracker, current, lead, false
recordingWatch = true
T = T + 60; fire("ENCOUNTER_START", 1, "Anara Chillwind", 1, 20)
T = T + 90; fire("ENCOUNTER_END", 1, "Anara Chillwind", 1, 20, 1)
inst = { name = "Tanaris", type = "none", id = 1 }
T = T + 60; fire("ZONE_CHANGED_NEW_AREA")
T = T + 31 * 60; fire("ZONE_CHANGED_NEW_AREA")
for id, raid in pairs(SoTDB.raid.raids) do if not before[id] then raidDone = raid.raidJson end end
IsInRaid, GetNumGroupMembers, GetRaidRosterInfo, GetNumGuildMembers, GetGuildRosterInfo = oldRaid, oldCount, oldRoster, oldGuild, oldInfo
''')
done = json.loads(lua.eval('raidDone') or '{}')
assert lua.eval('raidRecording') == 'Hyjal Summit' and lua.eval('raidLogging') and lua.eval('SoTDB.raid.current') is None
assert [b['name'] for b in done['bossKills']] == ['Anara Chillwind'] and len(done['players']) == 3, done
assert lua.eval('recordingWatch')
print('guild raid and recording watch ok')

# The tracker's error guard: a failing handler is reported once, recording goes on.
lua.execute(r'''
printed = {}
local real = SoT.raid.Tracker.OnChatLoot
SoT.raid.Tracker.OnChatLoot = function() error("boom 50%") end
fire("CHAT_MSG_LOOT", "x"); fire("CHAT_MSG_LOOT", "y")
SoT.raid.Tracker.OnChatLoot = real
fire("ENCOUNTER_START", 596, "Theka the Martyr", 1, 5)
''')
errs = [p for p in lua.eval('printed').values() if 'kept recording' in p]
log = [l for l in lua.eval('SoTDB.raid.debugLog').values() if 'ERROR CHAT_MSG_LOOT' in l]
print('guard:', len(errs), 'chat line,', len(log), 'log lines')
assert len(errs) == 1 and len(log) == 2
print('guard ok')

# Character saves: noisy events throttled, none in combat, JSON only at logout.
lua.execute(r'''
local ns = SoT.chars
simSaves = 0
local last
local function count() local c = SoTDB.chars.characters and SoTDB.chars.characters.Simmed; if c and c ~= last then last = c; simSaves = simSaves + 1 end end
ns.CollectCharacter = function() return { name = "Simmed", level = 60 } end
SoTDB.chars.json = nil
local function run() local l = timers or {}; timers = {}; for _, f in ipairs(l) do pcall(f) end end
T = T + 100; run()
local function fire2(e) T = T + 3; fire(e); run(); count() end
count(); simSaves = 0
fire2("PLAYER_EQUIPMENT_CHANGED")          -- a real change: saved
s1 = simSaves
fire2("PLAYER_XP_UPDATE"); fire2("PLAYER_MONEY"); fire2("PLAYER_XP_UPDATE")  -- noisy, within 60 s
s2 = simSaves
T = T + 61; fire2("PLAYER_MONEY")          -- a minute later: saved
s3 = simSaves
combat = true; fire2("PLAYER_EQUIPMENT_CHANGED")  -- in combat: waits
s4 = simSaves
combat = false; fire2("PLAYER_REGEN_ENABLED")     -- combat over: saved
s5 = simSaves
jsonBefore = SoTDB.chars.json
T = T + 5; fire2("PLAYER_XP_UPDATE")       -- noisy, left out ...
s6 = simSaves
fire("PLAYER_LOGOUT"); count()             -- ... taken at logout, JSON built
s7 = simSaves
''')
g = lua.globals()
print('saves', g.s1, g.s2, g.s3, g.s4, g.s5, g.s6, g.s7, 'json before logout', g.jsonBefore, 'after', (lua.eval('SoTDB.chars.json') or '')[:40])
assert (g.s1, g.s2, g.s3, g.s4, g.s5, g.s6, g.s7) == (1, 1, 2, 2, 3, 3, 4)
assert g.jsonBefore is None and 'Simmed' in lua.eval('SoTDB.chars.json')
print('saves ok')
