-- IcerTrain: real game lines (from a True Form session log) through ift.line, and the loop.
-- Run from the repo root: lua tests/IcerTrain_test.lua
local sent, timers, handlers, saved, id, clock = {}, {}, {}, {}, 0, 1000
LOG = ""
os.time = function() return clock end
function getMudletHomeDir() return "/profile" end
function send(c) sent[#sent + 1] = c end
function cecho(s) LOG = LOG .. s end
function tempTimer(d, f, rep) id = id + 1; timers[id] = { d = d, f = f, rep = rep }; return id end
function killTimer(i) timers[i] = nil end
function registerNamedEventHandler(_, _, event, fn) handlers[event] = fn end
function table.save(path, t) saved[path] = t end
function table.load(path, t) for k, v in pairs(saved[path] or {}) do t[k] = v end end

-- Gumshoe's repeat side, as IcerTrain sees it
local held, released = nil, 0
gum = { rep = { on = true }, running = false,
        hold = function(who, secs) held = { who = who, secs = secs } end,
        release = function(who) if held and held.who == who then held = nil end; released = released + 1 end }

dofile("packages/IcerTrain/src/IcerTrain.lua")

local function run(upTo)                              -- one-shot timers due within upTo seconds
  local due = {}
  for i, t in pairs(timers) do if not t.rep and t.d <= (upTo or 5) then due[#due + 1] = { i, t.f } end end
  table.sort(due, function(a, b) return a[1] < b[1] end)
  for _, d in ipairs(due) do timers[d[1]] = nil; d[2]() end
end
local function feed(text) for l in (text .. "\n"):gmatch("(.-)\n") do ift.line(l) end end
local function prompt(fatigue) ift.line(("[Pl: 1,161,954,734 100%% | Ki: 98%% | Fatigue: %d%%] [SP][3407/3408x G]"):format(fatigue)) end
local function expect(want, what)
  local got = table.concat(sent, " | "); sent = {}
  assert(got == want, "\n got: " .. got .. "\nwant: " .. want)
  print("OK  " .. (what or (want == "" and "(nothing)" or want)))
end
local function trans(t, g, b, extra, current)
  return ([[Icer Metamorphosis:
o------------------------------------------------------------o
 Current Form: %s Form
o------------------------------------------------------------o
 Form Progression:
  True Form:    %3d%% [                    ] <- Current
  Golden Form:  %3d%% [                    ]
  Black Form:   %3d%% [                    ] LOCKED
%so------------------------------------------------------------o
 Commands: transform <golden/black/revert/train>
           transform train (10-minute training session)
           harness zero (triggers Absolute Zero)]]):format(current or "True", t, g, b, extra and (extra .. "\n") or "")
end

-- Started mid-session: reads `trans`, then just lets the session run
ift.command("start"); expect("trans", "ift start reads trans first")
feed(trans(82, 0, 0, " - Training Active: 9:55 remaining"))
expect("", "a session already running: nothing sent")
assert(ift.session and ift.mastery["true"] == 82 and ift.at == "gravity")

-- The session, line by line as in the log
feed([[Your True Form mastery has increased to 83%.
Your aura flickers as you master your ki flow...
Your True Form mastery has increased to 99%.
Your True Form mastery has increased to 100%.
You have achieved PERFECT mastery of your True Form!
You can now unlock the Golden Form!]])
expect("stand", "100%: stands up, ending the session early")
assert(ift.mastery["true"] == 100 and not ift.session and LOG:find("Golden Form next, after the cooldown"))
run(); expect("trans", "then reads the exact cooldown")
feed(trans(100, 0, 0, " - Training Cooldown: 2:15 remaining"))
prompt(0); ift.tick(); expect("", "waits out the cooldown before transforming")

-- Cooldown over: transform golden (only now) and train
feed("You feel ready to train your form again.")
expect("transform golden | transform train", "cooldown over: transform golden, transform train")
feed([[You have unlocked the Golden Form! Starting at 1% mastery.
Form: Golden Form (1% mastery)
You sit down and begin focused training on your Golden Form.
Training will last 10 minutes and cost 50 ki per tick.]])
assert(ift.session and ift.form == "golden" and ift.mastery.golden == 1)

-- Senzu at 80% fatigue mid-session, once every 5 minutes
prompt(70); expect("", "70% fatigue: nothing")
prompt(85); expect("swallow senzu", "80%+ fatigue mid-session: swallow senzu")
feed([[You pluck the bean from Korin's Sacred Sprout and swallow it.
You feel completely refreshed and strong again.]])
prompt(90); expect("", "no second senzu within 5 minutes")
ift.lastSenzu = nil; prompt(90); expect("swallow senzu")
feed("You can not swallow a senzu bean again for 5 minutes.")
clock = clock + 200; prompt(90); expect("", "the game's own senzu wait is respected")
clock = clock + 101; prompt(90); expect("swallow senzu", "and once it's over, another")

-- Gumshoe: a case due mid-session waits for it; the session ends; the case goes; training resumes
handlers["gumshoe.repeat.starting"]()
assert(held and held.who == "IcerTrain" and held.secs >= 60 and held.secs <= 630)
print("OK  a case due mid-session is held (" .. held.secs .. "s)")
feed([[You focus on refining your natural power control...
Training complete! You cannot train again for 7:30.
You complete your training session, feeling more in tune with your form.]])
assert(held == nil and ift.gumPaused)
print("OK  session over: the held case goes, training steps aside")
expect("")
feed("You feel ready to train your form again."); ift.tick()
expect("", "the cooldown ending during the case: nothing yet")
prompt(0)                                             -- rested by the end of the case
handlers["gumshoe.repeat.done"]()
assert(gum.rep.claimed == "IcerTrain")
expect("dash e | focus 'instant' innkeeper | south | south | south | west | adjust max | transform train",
  "back at Jaco: dash e out of Jaco's area, then the instant, max gravity, trains")
feed("You sit down and begin focused training on your Golden Form.")

-- A case due during a cooldown just goes
feed("Training complete! You cannot train again for 7:30.")
handlers["gumshoe.repeat.starting"](); assert(held == nil and ift.gumPaused)
handlers["gumshoe.repeat.done"](); expect("dash e | focus 'instant' innkeeper | south | south | south | west | adjust max")
print("OK  a case due during a cooldown goes straight away")

-- Too early: the game's wait is used
ift.readyAt = clock - 10; ift.tick(); expect("transform train")
feed("You must wait 0:15 before you can train again.")
assert(ift.readyAt == clock + 15 and not ift.starting)
ift.tick(); expect("", "\"You must wait 0:15\": waits 15 seconds")
feed("You feel ready to train your form again."); expect("transform train")
feed("You sit down and begin focused training on your Golden Form.")

-- Golden mastered: Black Form next, east in the Isolation Chamber, from 0% fatigue
feed([[Your Golden Form mastery has increased to 100%.
You have achieved PERFECT mastery of your Golden Form!]]); expect("stand")
run(); expect("trans")
feed(trans(100, 100, 0, " - Training Cooldown: 7:00 remaining", "Golden"))
prompt(30); ift.tick()
expect("east | land | sleep", "Black next: east (no gravity by default), sleeps off fatigue during the cooldown")
prompt(10); ift.tick(); expect("", "still asleep")
prompt(0); ift.tick(); expect("", "rested, but still cooling down")
feed("You feel ready to train your form again.")
expect("wake | transform black | transform train", "cooldown over: wake, transform black, train")
feed("You sit down and begin focused training on your Black Form.")

-- Exhausted: the session ends, back to True Form; senzu (if ready) instead of sleeping
feed([[Your body is exhausted! You can no longer maintain your evolved form!
Training interrupted at 66% complete. Cooldown: 5:00
Your transformation training is interrupted.
You revert to your natural True Form, conserving your energy.]])
assert(not ift.session and ift.form == "true" and ift.readyAt == clock + 300)
print("OK  exhausted: session over, back in True Form, the 5:00 cooldown read from the game")
run(); expect("trans")
feed(trans(100, 100, 40, " - Training Cooldown: 5:00 remaining"))
prompt(100); ift.tick(); expect("land | sleep", "exhausted: sleeps through the cooldown")
ift.lastSenzu = nil
feed("You feel ready to train your form again.")
expect("wake | swallow senzu", "cooldown over but still tired: a senzu instead of more sleep")
ift.tick(); expect("transform black | transform train")
feed("You sit down and begin focused training on your Black Form.")

-- Black mastered: done
feed("You have achieved PERFECT mastery of your Black Form!"); expect("stand")
ift.tick()
assert(not ift.on and LOG:find("All three forms are mastered"))
print("OK  Black Form mastered: stops")

-- Settings: gravity in the Isolation Chamber, senzu %, gumshoe
ift.command("gravity", "on"); ift.command("senzu", "70"); ift.command("gumshoe", "off")
assert(saved["/profile/icertrain.lua"].blackGravity == true and saved["/profile/icertrain.lua"].senzuAt == 70)
ift.at = nil; ift.travel("black")
expect("focus 'instant' innkeeper | south | south | south | west | east | adjust max", "ift gravity on: adjust max in the chamber too")
ift.command("senzu", "off"); assert(ift.senzuAt == false)
dofile("packages/IcerTrain/src/IcerTrain.lua")
assert(ift.blackGravity == true and ift.senzuAt == false and ift.gumshoe == false)
print("OK  settings are saved and survive a reload")

-- Already mastered (e.g. started on a mastered form): moves on
ift.blackGravity = false
ift.mastery = {}; ift.on, ift.form, ift.at, ift.readyAt, ift.session = true, "true", "gravity", nil, false
ift.tick(); expect("transform train")
feed("You have already mastered your True Form at 100%.")
expect("transform golden | transform train", "\"already mastered\": on to the next form")

ift.command("status"); ift.command("help"); ift.command("stop")
-- MSDP: fatigue left of max -> % tired, like the prompt
local function ok(c, what) assert(c, what); print("OK  " .. what) end
ift.fatigue = nil
msdp = { FATIGUE = "767", FATIGUE_MAX = "767" }; handlers["msdp.FATIGUE"]()
ok(ift.fatigue == 0, "MSDP 767 of 767 left is 0% tired")
msdp.FATIGUE = "761"; handlers["msdp.FATIGUE"]()
ok(ift.fatigue == 1, "761 of 767 rounds to 1%")
msdp.FATIGUE = "100"; handlers["msdp.FATIGUE"]()
ok(ift.fatigue == 87, "100 of 767 left is 87% tired")
msdp = nil; MSDP = { Player = { Fatigue = 383, MaxFatigue = 767 } }; ift.onMSDP()
ok(ift.fatigue == 50, "the MSDP package's copy works too")
MSDP = nil; ift.fatigue = 7; ift.onMSDP(); ok(ift.fatigue == 7, "no MSDP: fatigue stays as the prompt said")

print("\nIcerTrain: ALL PASSED")
