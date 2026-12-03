-- Buffs: recasts from MSDP AFFECTS, and skips buffs MSDP LEARNED_SKILLS says you don't know.
-- Run from the repo root: lua tests/Buffs_test.lua
local sent, handlers, timers, saved, id = {}, {}, {}, {}, 0
LOG = ""
function getMudletHomeDir() return "/profile" end
function send(c) sent[#sent + 1] = c end
function cecho(s) LOG = LOG .. s end
function f(s) return s end                       -- Mudlet's f"" interpolation: the template is enough here
function tempTrigger() id = id + 1; return id end
local tt, EPOCH = {}, 1000
function tempTimer(secs, fn) id = id + 1; tt[id] = fn; return id end
function killTimer(i) tt[i] = nil end
function getEpoch() return EPOCH end
local function fireTimers() local t = tt; tt = {}; for _, fn in pairs(t) do fn() end end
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

-- focus 'all': one sweep for everything it covers; stances and ballad still by hand
msdp = { LEARNED_SKILLS = "barrier,kino tsurugi,iron will,kenjutsu,zanzoken", OPPONENT_LEVEL = "0" }
A.desired = { "barrier", "kino tsurugi", "iron will", "protection ballad" }
A.status, A._worked, A.focusAll = {}, {}, false
LOG = ""; A:setFocusAll("on"); ok(A.focusAll and LOG:find("hakai barrier", 1, true), "focusall on, and it warns the sweep casts every learned buff")
sent = {}; EPOCH = 2000; A:castAll()
ok(#sent == 3 and sent[1] == "focus 'all'" and sent[2] == "focus 'iron will'" and sent[3] == "play sheet ballad",
  "cast all: one focus 'all', then iron will and the ballad by hand")
ok(A.status.barrier == nil or A.status.barrier.active ~= false, "swept buffs are counted as sent")

-- two expiries in the same second share one sweep; a later one gets its own
A.status = { barrier = { active = true, castAt = 1 }, ["kino tsurugi"] = { active = true, castAt = 1 } }
sent = {}; EPOCH = 3000; A:rebuff("barrier"); EPOCH = 3000.4; A:rebuff("kino tsurugi")
ok(#sent == 1 and sent[1] == "focus 'all'", "two buffs ending together: one sweep")
EPOCH = 3005; A.status["kino tsurugi"] = { active = true, castAt = 1 }; sent = {}; A:rebuff("kino tsurugi")
ok(#sent == 1 and sent[1] == "focus 'all'", "a buff ending later: another sweep")

-- in a fight a sweep saves nothing: buffs allowed in combat are focused one by one
msdp.OPPONENT_LEVEL = "50"; A.allowInCombat = { barrier = true }
A.status.barrier = { active = true, castAt = 1 }; sent = {}; A:rebuff("barrier")
ok(#sent == 1 and sent[1] == "focus 'barrier'", "in combat: focus 'barrier', not a sweep")
msdp.OPPONENT_LEVEL = "0"; A.allowInCombat = {}

-- kenjutsu and iron will: never both
A.status = { ["iron will"] = { active = true, castAt = 1 } }
ok(not A:_ready("kenjutsu"), "kenjutsu isn't tried while iron will is up")
LOG = ""; A:add("kenjutsu")
ok(LOG:find("can't be held together", 1, true) and not table.concat(A.desired, ","):find("kenjutsu"), "adding kenjutsu next to iron will is refused")
A.focusAll = false; A.status = {}; sent = {}
A.desired = { "iron will", "kenjutsu" }; A:castAll()
ok(#sent == 1 and sent[1] == "focus 'iron will'", "both on an old list: only the first stance is focused")
ok(A.known["iron will"] and A.castMsgs["iron will"], "iron will is a built-in buff with its cast line")

-- gear swap for buffing
A.desired = { "barrier" }; A.status = {}; A.focusAll = false
A.gearNow, A.gearBack = nil, nil
LOG = ""; A:setGear("2"); ok(A.gearBuff == "2", "autobuff gear 2")
sent = {}; LOG = ""; A:castAll()
ok(#sent == 1 and sent[1] == "focus 'barrier'" and LOG:find("don't know which set to go back to", 1, true),
  "no set seen yet: buffs without swapping, and says why")
A:onGearLoaded("str(#1)"); ok(A.gearNow == 1, "old line Loaded str(#1) Gear: you wear set 1")
-- the trigger, on today's lines
local function gearLine(line)
  for _, pat in ipairs({ "^Loaded (.+) %(#(%d+)%): %d+ of %d+ pieces%.", "^You are already wearing (.+) %(#(%d+)%), %d+ of %d+ pieces%.",
                          "^Loaded (.+) Gear %(%d+ items%)!$" }) do
    local a, b = line:match(pat)
    if a then matches = { line, a, b }; dofile("packages/Buffs/src/triggers/Gear_Loaded.lua"); return true end
  end
end
gearLine("Loaded piccolo (#2): 29 of 29 pieces."); ok(A.gearNow == 2, "Loaded piccolo (#2): 29 of 29 pieces. -> set 2")
gearLine("You are already wearing Set 1 (#1), 29 of 29 pieces."); ok(A.gearNow == 1, "already wearing Set 1 (#1) -> set 1")
A.status = {}; sent = {}; A:castAll()
ok(sent[1] == "gear 2" and sent[2] == "focus 'barrier'" and #sent == 2, "swaps to gear 2, then buffs")
A:onGearLoaded("wis(#2)"); ok(A.gearNow == 1, "our own swap doesn't change the set to go back to")
A:onActivate("barrier"); ok(#sent == 2, "a buff landing keeps the gear on a little longer")
fireTimers(); ok(sent[3] == "gear 1" and A._gearWrapped == nil, "quiet for a while: back to gear 1")
msdp.OPPONENT_LEVEL = "50"; A.allowInCombat = { barrier = true }; A.status = {}; sent = {}; A:castAll()
ok(#sent == 1 and sent[1] == "focus 'barrier'", "never swaps gear in a fight")
msdp.OPPONENT_LEVEL = "0"; A.allowInCombat = {}
A:onGearLoaded("Set 3"); A:setGear("best wis"); A.status = {}; sent = {}; A:castAll(); fireTimers()
ok(sent[1] == "wear best wis" and sent[3] == "gear 3", "best wis: wear best wis, back to the set you had (3)")
A:setGear("back 1"); A.status = {}; sent = {}; A:castAll(); fireTimers()
ok(sent[#sent] == "gear 1", "autobuff gear back 1 overrides the last loaded set")
A:setGear("off"); A.status = {}; sent = {}; A:castAll(); ok(#sent == 1, "gear off: no swap")

-- long buffs (Lasting Focus: +160 minutes): durations relearned when MSDP sees the expiry first
A.desired = { "barrier" }; A.durations = { barrier = 1800 }
A.status = { barrier = { active = true, castAt = os.time() - 11400, msdpActive = true } }
msdp.AFFECTS = ""; sent = {}; handlers["msdp.AFFECTS"]()
ok(A.durations.barrier >= 11400, "190-minute barrier: duration learned from the MSDP expiry")

-- ...and the cast time survives a Mudlet restart
A:onActivate("barrier"); local at = A.since.barrier
ok(at and saved["/profile/AutoBuff_data.lua"].since.barrier == at, "cast time saved")
AutoBuff = nil; dofile("packages/Buffs/src/scripts/Buffs.lua"); A = AutoBuff
ok(A.status.barrier and A.status.barrier.castAt == at and A.status.barrier.restored, "after a restart the countdown resumes")
A.enabled = true; msdp.AFFECTS = "barrier"; sent = {}; handlers["msdp.AFFECTS"]()
ok(A.status.barrier.msdpActive and #sent == 0, "MSDP confirms it: nothing cast")
AutoBuff = nil; dofile("packages/Buffs/src/scripts/Buffs.lua"); A = AutoBuff; A.enabled = true
msdp.AFFECTS = "zanzoken"; sent = {}; handlers["msdp.AFFECTS"]()
ok(sent[1] == "focus 'barrier'" and A.durations.barrier >= 11400, "ran out while Mudlet was closed: recast, and the duration isn't spoiled")
saved["/profile/AutoBuff_data.lua"].since = { barrier = os.time() - 99999 }
AutoBuff = nil; dofile("packages/Buffs/src/scripts/Buffs.lua")
ok(AutoBuff.status.barrier == nil, "a cast time older than the buff lasts is dropped")

-- dying wipes every buff at once: that's not how long they last
AutoBuff = nil; saved["/profile/AutoBuff_data.lua"].durations = { barrier = 69, zanzoken = 1800, ["iron will"] = 68 }
dofile("packages/Buffs/src/scripts/Buffs.lua"); A = AutoBuff; A.enabled = true
ok(A.durations.barrier == nil and A.durations["iron will"] == nil and A.durations.zanzoken == 1800,
  "durations under 2 minutes saved by 26.12.3.1-3 are dropped on load")
A.desired = { "barrier", "zanzoken", "iron will" }
local t0 = os.time() - 69
A.status = { barrier = { active = true, castAt = t0, msdpActive = true }, zanzoken = { active = true, castAt = t0, msdpActive = true },
             ["iron will"] = { active = true, castAt = t0, msdpActive = true } }
msdp.AFFECTS = ""; sent = {}; handlers["msdp.AFFECTS"]()
ok(A.durations.barrier == nil and A.durations.zanzoken == 1800, "all buffs gone at once (death): nothing learned")
ok(#sent >= 1, "but they are still recast")
A.status = { zanzoken = { active = true, castAt = os.time() - 900, msdpActive = true } }
msdp.AFFECTS = "barrier"; handlers["msdp.AFFECTS"]()
ok(A.durations.zanzoken == 1800, "one buff gone early by MSDP doesn't shorten what we know")
A.status = { zanzoken = { active = true, castAt = os.time() - 900 } }; A:rebuff("zanzoken")
ok(A.durations.zanzoken == 900, "its fade line does (exact)")
A.status = { zanzoken = { active = true, castAt = os.time() - 60 } }; A:rebuff("zanzoken")
ok(A.durations.zanzoken == 900, "a fade line after 60 s isn't a duration either")

-- heal tick from the prompt's game hour
local realTime, T = os.time, 10000
os.time = function() return T end
A = AutoBuff; A.healTickAt = nil; A._gameHour = nil
A:_onGameHour(17); ok(A.healTickAt == nil, "the first hour seen is only a reference")
T = 10003; A:_onGameHour(17); T = 10005; A:_onGameHour(18)
ok(A.healTickAt == 10005, "the hour changes 2 s after the last prompt: that's the tick")
T = 10040; A:_onGameHour(18); T = 10085; A:_onGameHour(19)
ok(A.healTickAt == 10005, "a new hour after a 45 s gap the countdown already covers: kept")
T = 10164; A:_onGameHour(19); T = 10167; A:_onGameHour(20)
ok(A.healTickAt == 10167, "a fresh hour change re-anchors the countdown (drift fixed)")
T = 10180; A:_onGameHour(20); T = 10250; A:_onGameHour(21)
ok(A.healTickAt == 10167, "after a quiet spell, a tick the countdown already expects there is kept")
A.healTickAt = 9000; T = 10360; A:_onGameHour(21); T = 10400; A:_onGameHour(22)
ok(A.healTickAt == 10400, "a 40 s quiet spell the countdown has no tick in: the new hour is used")
os.time = realTime

print("\nBuffs: ALL PASSED")
