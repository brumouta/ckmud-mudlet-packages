-- Buffs: recasts from MSDP AFFECTS, and skips buffs MSDP LEARNED_SKILLS says you don't know.
-- Run from the repo root: lua tests/Buffs_test.lua
local sent, handlers, timers, saved, id = {}, {}, {}, {}, 0
LOG = ""
function getMudletHomeDir() return "/profile" end
function send(c) sent[#sent + 1] = c end
function cecho(s) LOG = LOG .. s end
function f(s) return s end                       -- Mudlet's f"" interpolation: the template is enough here
function tempTrigger() id = id + 1; return id end
function killTrigger() end
function registerNamedEventHandler(_, _, event, fn) handlers[event] = fn end
function registerNamedTimer(_, name, _, fn) timers[name] = fn end
function deleteNamedTimer(_, name) timers[name] = nil end
function sendMSDP() end
function table.save(path, t) saved[path] = t end
function table.load(path, t) for k, v in pairs(saved[path] or {}) do t[k] = v end end
local function ok(c, what) assert(c, what); print("OK  " .. what) end

dofile("packages/Buffs/src/scripts/Buffs.lua")
local A = AutoBuff

-- Vorricer's LEARNED_SKILLS (from msdp show)
msdp = { LEARNED_SKILLS = "energy shield,zanzoken,taiyoken,multiform,hasshuken,unravel defense,herculean force,"
  .. "resonance,heal,barrier,instant trans,restoration,infravision,revitalize,invigorate,kino tsurugi,kenjutsu,"
  .. "battle respite,iron will,purification", OPPONENT_LEVEL = "0" }

ok(A:_canCast("barrier") and A:_canCast("kino tsurugi"), "learned buffs can be cast")
ok(not A:_canCast("demonic") and not A:_canCast("hakai barrier"), "Demon and Angel buffs not learned can't")
ok(A:_canCast("protection ballad"), "a buff cast another way (play sheet ballad) is never skipped")

LOG = ""; A:add("barrier"); A:add("demonic")
local _, warned = LOG:gsub("won't be cast until you learn it", "")
ok(warned == 1, "add warns once: for demonic, not barrier")

A.enabled = true; sent = {}; LOG = ""
A:castAll()
ok(#sent == 1 and sent[1] == "focus 'barrier'", "cast all sends barrier only")
ok(LOG:find("skipping", 1, true) and A.status.demonic == nil, "and says demonic is skipped, without marking it active")
LOG = ""; A:castAll(); ok(not LOG:find("skipping", 1, true), "the skip is only said once")

sent = {}; A:_retryExpired()
ok(#sent == 0 or (#sent == 1 and sent[1] == "focus 'barrier'"), "the 3-minute retry never sends demonic")
for _, c in ipairs(sent) do ok(c ~= "focus 'demonic'", "no demonic in the retry") end

-- AFFECTS drives the recast (already the case before; still works)
A.status = {}
msdp.AFFECTS = "barrier"; handlers["msdp.AFFECTS"]()
ok(A.status.barrier and A.status.barrier.msdpActive, "barrier seen in AFFECTS")
sent = {}; msdp.AFFECTS = ""; handlers["msdp.AFFECTS"]()
ok(sent[1] == "focus 'barrier'", "barrier gone from AFFECTS: recast")

-- a buff seen working is never skipped, whatever LEARNED_SKILLS says (names that differ)
msdp.AFFECTS = "demonic"; handlers["msdp.AFFECTS"]()
ok(A:_canCast("demonic"), "seen in AFFECTS: castable")

-- no LEARNED_SKILLS yet (MSDP not sending it): nothing is skipped
msdp = { OPPONENT_LEVEL = "0" }; A._worked = {}
ok(A:_canCast("hakai barrier"), "without LEARNED_SKILLS every buff is cast as before")

LOG = ""; A:showBuffs(); ok(LOG:find("hakai barrier"), "autobuff buffs still lists everything")

print("\nBuffs: ALL PASSED")
