import sys, os
from lupa import lua51
DIR = sys.argv[1]
FILES = ['Util.lua', 'Core.lua', 'Ledger.lua', 'Sync.lua', 'Export.lua']
sent_kinds = []
bus = []  # (sender, text)

def client(player, officer=True):
    lua = lua51.LuaRuntime()
    lua.globals().py_send = lambda text: (bus.append((player, text)), sent_kinds.append((player, text)))
    lua.execute(r'''
PLAYER = "%s"; OFFICER = %s
clock = 1767225600 -- 2026-01-01
function GetServerTime() return clock end
function IsInGuild() return true end
date = os.date
function GetGuildInfo() return "SoT" end
function print() end
roster = { "Alpha One", "Beta Two", "Gamma Alt", "Delta Main", "Officer A", "Officer B" }
function GetNumGuildMembers() return #roster end
offline = {}
function GetGuildRosterInfo(i) local n = roster[i]; return n, "r", ((n == "Officer A" or n == "Officer B" or n == "Officer C") and 0 or 5), nil, nil, nil, nil, nil, not offline[n] end
function UnitName(u) local f, l = PLAYER:match("^(%%S+) (%%S+)$"); return f, l end
vnow = 0
C_Timer = { After = function(d, f) table.insert(later, { at = vnow + d, f = f }) end, NewTicker = function() end }
later = {}
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
local libs = {
  ["AceComm-3.0"] = { Embed = function(_, t) t.SendCommMessage = function(self, p, text) py_send(text) end; t.RegisterComm = function(self, p, f) handler = f end; return t end },
  ["AceSerializer-3.0"] = { Serialize = function(_, m) return ser(m) end, Deserialize = function(_, m) return true, assert(loadstring("return " .. m))() end },
  ["LibDeflate"] = { CompressDeflate = function(_, x) return x end, DecompressDeflate = function(_, x) return x end,
    EncodeForWoWAddonChannel = function(_, x) return x end, DecodeForWoWAddonChannel = function(_, x) return x end },
}
function LibStub(n) return libs[n] end
function ser(v)
  local t = type(v)
  if t == "table" then
    local parts = {}
    for k, x in pairs(v) do parts[#parts + 1] = "[" .. ser(k) .. "]=" .. ser(x) end
    return "{" .. table.concat(parts, ",") .. "}"
  elseif t == "string" then return string.format("%%q", v)
  else return tostring(v) end
end
SoT = { Adopt = function(_, v) return v end, L = function(t) return t end, EncodeJSON = function(t) return t end, commands = {} }
ns = {}
''' % (player, 'true' if officer else 'false'))
    load = lua.eval('function(src, name) local f = assert(loadstring(src, name)); f("SoT_EPGP", ns) end')
    for f in FILES:
        load(open(os.path.join(DIR, f)).read(), f)
    lua.execute('ns.InitDB(); ns.Sync:Init()')
    return lua

def deliver(clients):
    """Messages arrive at once; timers run in time order across clients."""
    now = 0.0
    while True:
        while bus:
            sender, text = bus.pop(0)
            for name, c in clients.items():
                if name != sender:
                    c.globals().handler(None, text, None, sender)
        best = None
        for c in clients.values():
            at = c.eval('(function() local m for i, t in ipairs(later) do if not m or t.at < later[m].at then m = i end end return m and later[m].at end)()')
            if at is not None and (best is None or at < best[0]):
                best = (at, c)
        if not best:
            return
        now = best[0]
        for c in clients.values():
            c.execute('vnow = %r' % now)
        best[1].execute('local m for i, t in ipairs(later) do if not m or t.at < later[m].at then m = i end end local t = table.remove(later, m); t.f()')
    
A = client("Officer A"); B = client("Officer B")
clients = {"Officer A": A, "Officer B": B}
bus.clear()
# A writes 3 months of rows while B is away (B hears nothing)
A.execute('''
for m = 0, 2 do
  clock = 1767225600 + m * 31 * 86400
  ns.Ledger:Adjust("Alpha One", 10, 0, "m" .. m)
  ns.Ledger:Adjust("Beta Two", 5, 0, "m" .. m)
end''')
bus.clear()
# B has one old row A lacks (month 0)
B.execute('clock = 1767225600 + 3600; ns.Ledger:Adjust("Beta Two", 0, 7, "only B")')
bus.clear()
# Now both at month 2 + 1 day: B queries
for c in (A, B): c.execute('clock = 1767225600 + 2 * 31 * 86400 + 86400')
B.execute('ns.Sync:Query()')
deliver(clients)
cnt = 'local n = 0; for _ in pairs(ns.db.entries) do n = n + 1 end; return n'
print('A rows', A.execute(cnt), 'B rows', B.execute(cnt))
assert A.execute(cnt) == 7 and B.execute(cnt) == 7, 'both have all rows'

# Second query when in sync: answer has only last-day rows (none) 
sent = []
B.execute('ns.Sync:Query()')
q = bus[0][1]
rows = A.eval('function(t) local q = assert(loadstring("return " .. t))(); return #ns.Sync:RowsFor(q) end')(q)
print('rows for an in-sync query:', rows)
assert rows == 2, 'only the last day, not all 7'
deliver(clients)

# Old-style query (no digest, since=0) still answered fully
rows = A.eval('function() return #ns.Sync:RowsFor({ since = 0 }) end')()
assert rows == 7

# Many rows -> parts
A.execute('for i = 1, 400 do ns.Ledger:Adjust("Alpha One", 1, 0, "bulk" .. i) end')
bus.clear()
C = client("Officer C")
C.execute('table.insert(roster, "Officer C")')
for c in (A, C): c.execute('clock = clock + 10')
clients2 = {"Officer A": A, "Officer C": C}
C.execute('ns.Sync:Query()')
deliver(clients2)
print('new officer C rows', C.execute(cnt), 'A rows', A.execute(cnt))
assert C.execute(cnt) == A.execute(cnt) == 407

# Alts: A links, B learns via V; rows go to the main
A.execute('assert(ns.Ledger:SetAlt("Gamma Alt", "Delta Main"))')
deliver(clients)
assert B.eval('ns.MainOf("Gamma Alt")') == "Delta Main", 'B got the link'
A.execute('ns.Ledger:Adjust("Gamma Alt", 20, 0, "alt ep")')
deliver(clients)
assert B.eval('ns.Ledger:StandingOf("Gamma Alt").ep') == 20
assert B.eval('ns.Ledger:StandingOf("Delta Main").ep') == 20
row = A.eval('ns.Ledger:Recent("Delta Main", 1)[1]')
assert row.name == "Delta Main" and row.char == "Gamma Alt"
# errors
assert A.eval('select(2, ns.Ledger:SetAlt("Delta Main", "Delta Main"))') is not None
assert A.eval('select(2, ns.Ledger:SetAlt("Delta Main", "Alpha One"))') is not None  # a main with alts
# alt of an alt resolves to the main
A.execute('assert(ns.Ledger:SetAlt("Beta Two", "Gamma Alt"))')
assert A.eval('ns.MainOf("Beta Two")') == "Delta Main"
# removal
A.execute('ns.Ledger:SetAlt("Gamma Alt", nil)')
deliver(clients)
assert B.eval('ns.MainOf("Gamma Alt")') == "Gamma Alt"
# alts travel in R to the new officer
C.execute('ns.Sync:Query()'); deliver(clients2)
assert C.eval('ns.MainOf("Beta Two")') == "Delta Main"
# export carries alt and alts
exp = A.eval('ns.Export:Build()')
alts = [exp.alts[i].alt for i in range(1, len(exp.alts) + 1)]
print('export alts', alts)
assert alts == ["Beta Two"]
withalt = [e for e in exp.entries.values() if e.alt == "Gamma Alt"]
assert len(withalt) == 1 and withalt[0].character == "Delta Main"
# linking an alt with a standing moves it to the main
A.execute('ns.Ledger:Adjust("Alpha One", 0, 30, "gp before link")')
before = A.eval('ns.Ledger:Standings()["Alpha One"].ep'), A.eval('ns.Ledger:Standings()["Alpha One"].gp')
main_before = A.eval('ns.Ledger:StandingOf("Officer B").ep')
A.execute('assert(ns.Ledger:SetAlt("Alpha One", "Officer B"))')
deliver(clients)
assert A.eval('ns.Ledger:Standings()["Alpha One"].ep') == 0 and A.eval('ns.Ledger:Standings()["Alpha One"].gp') == 0
assert B.eval('ns.Ledger:StandingOf("Alpha One").ep') == main_before + before[0]
assert B.eval('ns.Ledger:StandingOf("Officer B").gp') == before[1]
# undo of an old alt row stays on the alt's own name
oldid = A.eval('(function() for id, r in pairs(ns.db.entries) do if r.name == "Alpha One" and r.reason == "gp before link" then return id end end end)()')
u = A.eval('function(id) return ns.Ledger:Undo(id) end')(oldid)
assert u.name == "Alpha One", u.name

# --- 1. a broken row from an officer is refused, the ledger keeps working
B.execute('ns.Sync:SendEntries({ { id = "bad:1", name = "Alpha One", ep = 5 }, { id = "bad:2", name = "Alpha One", t = clock, ep = 1e12 }, { id = "good:1", name = "Alpha One", t = clock, ep = 3, kind = "ep" } })')
deliver(clients)
assert A.eval('ns.db.entries["bad:1"]') is None and A.eval('ns.db.entries["bad:2"]') is None
assert A.eval('ns.db.entries["good:1"] ~= nil')
A.execute('ns.Ledger:LatestTime(); ns.Ledger:Recent(nil, 5); ns.Sync:Digest()')
# a bad row already stored is removed at load
A.execute('ns.db.entries["old:bad"] = { id = "old:bad", name = "X" }; SoT_EPGPDB = ns.db; ns.InitDB()')
assert A.eval('ns.db.entries["old:bad"]') is None and A.eval('ns.db.entries["good:1"] ~= nil')

# --- 2. decay: once a week, also when two officers do it
cntdecay = 'local n = 0; for id in pairs(ns.db.entries) do if id:find("^decay:") then n = n + 1 end end; return n'
A.execute('ns.Ledger:Decay(10)'); n1 = A.execute(cntdecay)
A.execute('ns.Ledger:Decay(10)')
assert A.execute(cntdecay) == n1, 'second click same week writes nothing new'
B.execute('ns.Ledger:Decay(10)')  # B before hearing A
deliver(clients)
assert A.execute(cntdecay) == n1 and B.execute(cntdecay) == n1, 'two officers: one decay'
assert A.eval('ns.Ledger:DecayThisWeek().rows') == n1
A.execute('ns.Ledger:Decay(10, true)')
assert A.execute(cntdecay) > n1, 'force writes another'
deliver(clients)
A.execute('clock = clock + 8 * 86400')
assert A.eval('ns.Ledger:DecayThisWeek()') is None, 'a new week'

# --- 3. one officer answers a query
sent_kinds.clear()
D = client("Delta Main", officer=False)
allc = {"Officer A": A, "Officer B": B, "Delta Main": D}
for c in allc.values(): c.execute('clock = clock + 100')
D.execute('ns.Sync:Query()')
# run timers: first answerer at 1 s, standby at 30+ s - deliver runs all timers, so mark order
deliver(allc)
answerers = {p for p, t in sent_kinds if '"R"' in t}
print('answered by', answerers)
assert answerers == {"Officer A"}, answerers
assert D.execute(cnt) == A.execute(cnt)
# A offline: B answers
sent_kinds.clear()
for c in allc.values(): c.execute('offline["Officer A"] = true')
del allc["Officer A"]
for c in allc.values(): c.execute('clock = clock + 60')
D.execute('ns.Sync:Query()'); deliver(allc)
got = {p for p, t in sent_kinds if '"R"' in t}; print('A offline ->', got); assert got == {"Officer B"}

# --- 4. sync status line (the window's status bar)
st = D.eval('ns.Sync:StatusText()')
print('status D:', st)
assert st.startswith('synced with Officer B just now ('), st
assert 'waiting' not in st
D.execute('C_ChatInfo = { InChatMessagingLockdown = function() return true end }; ns.Sync:SendSettings()')
st = D.eval('ns.Sync:StatusText()'); print('locked D:', st)
assert 'messages waiting: 1 (chat lockdown)' in st
D.execute('C_ChatInfo = nil; clock = clock + 7200')
assert 'synced with Officer B 2 h ago' in D.eval('ns.Sync:StatusText()')
B.execute('ns.Ledger:Adjust("Alpha One", 1, 0, "after")'); deliver(allc)
st = D.eval('ns.Sync:StatusText()'); print('after a change:', st)
assert 'last change from Officer B just now' in st
E = client("Officer E")
assert E.eval('ns.Sync:StatusText()') == 'not synced yet'
E.execute('ns.Sync:Query()')
assert E.eval('ns.Sync:StatusText()').startswith('asking officers')
E.execute('clock = clock + 120')
assert E.eval('ns.Sync:StatusText()').startswith('no officer answered')
print('all ok')
