-- ift: trains the Icer forms - True, Golden, then Black - to 100% mastery. Type `ift help`.
-- True and Golden train in the gravity room on Iceria (max gravity), Black one room east in the
-- Isolation Chamber (a resting zone: Black burns a lot of fatigue). Each `transform train` session
-- lasts 10 minutes, then there's a cooldown. At 100% it stands up (that ends the session early)
-- and moves to the next form once the cooldown is over. Between sessions it sleeps off fatigue,
-- swallows a senzu when that's quicker, and steps aside for Gumshoe's `gum repeat` cases.
ift = ift or {}
local I = ift

-- ---------------------------------------------------------------- settings (saved)
local FILE = (type(getMudletHomeDir) == "function" and getMudletHomeDir() or ".") .. "/icertrain.lua"
if I.blackGravity == nil then I.blackGravity = false end   -- adjust max in the Isolation Chamber too
if I.senzuAt == nil then I.senzuAt = 80 end                 -- fatigue % for a senzu mid-session (false: never)
if I.gumshoe == nil then I.gumshoe = true end               -- fit around Gumshoe's `gum repeat`

function I.save()
  if type(table.save) == "function" then
    pcall(table.save, FILE, { blackGravity = I.blackGravity, senzuAt = I.senzuAt or "off", gumshoe = I.gumshoe })
  end
end

local function load()
  local t = {}
  if type(table.load) == "function" then pcall(table.load, FILE, t) end   -- no file yet: nothing loaded
  if type(t.blackGravity) == "boolean" then I.blackGravity = t.blackGravity end
  if t.senzuAt == "off" then I.senzuAt = false elseif tonumber(t.senzuAt) then I.senzuAt = tonumber(t.senzuAt) end
  if type(t.gumshoe) == "boolean" then I.gumshoe = t.gumshoe end
end
load()

-- ---------------------------------------------------------------- the game
I.FORMS = { "true", "golden", "black" }
I.NAMES = { ["true"] = "True", golden = "Golden", black = "Black" }
I.TRANSFORM = { ["true"] = "transform revert", golden = "transform golden", black = "transform black" }
I.ROUTE = { "focus 'instant' innkeeper", "south", "south", "south", "west" }   -- to the gravity room
I.REST_ABOVE = { golden = 50, black = 0 }   -- before a session, sleep (or senzu) when fatigue is above this %
I.SENZU_EVERY = 300                         -- a senzu every 5 minutes at most
I.SESSION = 600
I.COOLDOWN_GUESS = 450                      -- until `trans` or the game says exactly

-- ---------------------------------------------------------------- state
I.on = false
I.mastery = I.mastery or {}     -- form -> %
I.form = I.form or nil          -- the form you're in
I.session = false               -- a training session is running
I.readyAt = nil                 -- epoch the cooldown ends (nil: none known)
I.at = nil                      -- "gravity" | "chamber" | nil (unknown, e.g. after a Gumshoe case)
I.sleeping = false
I.fatigue = nil                 -- % tired, as the prompt shows it (Fatigue: 12%), or from MSDP
I.lastSenzu = I.lastSenzu or nil

local function info(color, msg) cecho("\n<" .. color .. ">[ift] <white>" .. msg .. "\n") end
local function now() return os.time() end
local function key(name) name = name and name:lower(); return I.NAMES[name] and name or nil end
local function mmss(s) s = math.max(0, math.floor(s)); return string.format("%d:%02d", math.floor(s / 60), s % 60) end
local function gum() return type(rawget(_G, "gum")) == "table" and rawget(_G, "gum") or nil end

-- the first form below 100% (nil: all mastered)
function I.target()
  for _, f in ipairs(I.FORMS) do
    if (I.mastery[f] or 0) < 100 then return f end
  end
end

function I.spot(f) return f == "black" and "chamber" or "gravity" end

function I.travel(f)
  local spot = I.spot(f)
  if I.at == spot then return end
  if I.at == "gravity" and spot == "chamber" then
    send("east")
  elseif I.at == "chamber" and spot == "gravity" then
    send("west")
  else
    -- back from a Gumshoe case: Jaco's area blocks instant transmission, so leave it first
    if I.leaveJaco then send("dash e"); I.leaveJaco = false end
    for _, cmd in ipairs(I.ROUTE) do send(cmd) end
    if spot == "chamber" then send("east") end
  end
  if spot == "gravity" or I.blackGravity then send("adjust max") end
  I.at = spot
end

local function senzuReady() return not I.lastSenzu or now() - I.lastSenzu >= I.SENZU_EVERY end

function I.senzu()
  I.lastSenzu = now()
  send("swallow senzu")
end

function I.sleep()
  I.sleeping = true
  send("land")      -- can't sleep while flying
  send("sleep")
end

-- ---------------------------------------------------------------- the loop (every 3 s, and on game lines)
function I.tick()
  if not I.on or I.gumPaused or I.session or I.reading then return end
  if I.starting and now() - I.starting < 10 then return end   -- waiting for transform train's answer
  local f = I.target()
  if not f then return I.finished() end
  local cooling = I.readyAt and now() < I.readyAt + 5
  local limit = I.REST_ABOVE[f]
  -- once asleep, sleep it all off (sleeping is the best way to restore fatigue)
  local tired = limit and I.fatigue and (I.fatigue > limit or (I.sleeping and I.fatigue > 0))

  if not I.sleeping then I.travel(f) end
  if tired then
    if not cooling and senzuReady() then        -- quicker than sleeping it off
      if I.sleeping then send("wake"); I.sleeping = false end
      I.senzu()
      I.fatigue = 0
    elseif not I.sleeping then
      I.sleep()
    end
    return
  end
  if cooling then return end
  if I.sleeping then send("wake"); I.sleeping = false end
  if I.form ~= f then send(I.TRANSFORM[f]); I.form = f end   -- only now: a new form costs fatigue
  send("transform train")
  I.starting = now()
end

-- ---------------------------------------------------------------- start / stop
function I.start()
  if I.on then return info("white", "Already training. ift stop to stop.") end
  I.on, I.at, I.starting, I.gumPaused = true, nil, nil, nil
  I.onMSDP()                                  -- fatigue right away when MSDP knows it
  local g = gum()
  if g and g.running then
    I.gumPaused = true
    info("white", "A Gumshoe case is running: training starts once it's done.")
  end
  I.read()
  if I.timer then killTimer(I.timer) end
  I.timer = tempTimer(3, I.tick, true)
  info("green", "Training the Icer forms. ift stop to stop.")
end

-- `trans` shows each form's mastery and any session or cooldown
function I.read()
  I.reading = true
  send("trans")
  if I.readTimer then killTimer(I.readTimer) end
  I.readTimer = tempTimer(5, function() I.readTimer = nil; I.reading = false; I.tick() end)
end

function I.stop(quiet)
  if I.timer then killTimer(I.timer) end
  I.timer = nil
  local was = I.on
  I.on, I.gumPaused, I.starting = false, nil, nil
  I.release()
  if was and not quiet then info("white", "Stopped. A session already running carries on by itself.") end
end

function I.finished()
  I.stop(true)
  info("green", "All three forms are mastered - nothing left to train until your next remort or prestige.")
end

-- ---------------------------------------------------------------- Gumshoe's `gum repeat`
-- A case due during a session waits for it (Gumshoe holds up to 10 minutes). A case due during a
-- cooldown goes ahead; once Gumshoe is back at Jaco, training picks up again from wherever it is.
function I.gumshoeStarting()
  if not I.on or not I.gumshoe then return end
  local g = gum()
  if I.session and g and g.hold then
    local left = I.sessionEnds and (I.sessionEnds - now()) or I.SESSION
    g.hold("IcerTrain", math.min(I.SESSION, math.max(60, left)) + 30)
    I.holding = true
    return info("cyan", "Gumshoe's next case waits for this training session.")
  end
  I.pause()
end

-- step aside for a case: wake up, forget where we are
function I.pause()
  I.gumPaused, I.at, I.starting = true, nil, nil
  if I.sleeping then send("wake"); I.sleeping = false end
  info("cyan", "Off to Gumshoe's case: training carries on when it's done.")
end

-- a session ended: let a held case go
function I.release()
  if not I.holding then return end
  I.holding = false
  local g = gum()
  if I.on then I.pause() end
  if g and g.release then g.release("IcerTrain") end
end

function I.gumshoeDone()
  if not I.gumPaused then return end
  I.gumPaused = nil
  if not I.on then return end
  local g = gum()
  if g and g.rep then g.rep.claimed = "IcerTrain" end
  I.leaveJaco = true
  info("green", "Gumshoe's case is done: back to training.")
  I.tick()
end

-- ---------------------------------------------------------------- game lines (every-line trigger)
local function sessionOver(cooldown)
  I.session, I.sessionEnds, I.starting = false, nil, nil
  I.readyAt = now() + (cooldown or I.COOLDOWN_GUESS)
  I.release()
end

-- A new fatigue % (0 = rested): mid-session, a senzu once it's high
local function setFatigue(pct)
  I.fatigue = pct
  if I.on and I.session and I.senzuAt and I.fatigue >= I.senzuAt and senzuReady() then I.senzu() end
end

-- MSDP sends what's left (FATIGUE of FATIGUE_MAX, 767/767 when rested); the prompt shows how
-- tired you are. Mudlet's own msdp table first (fresh in the msdp.FATIGUE event), else the
-- MSDP package's copy. nil without MSDP: then the prompt is the only source.
function I.msdpFatigue()
  local m, P = rawget(_G, "msdp"), rawget(_G, "MSDP")
  local left, max
  if type(m) == "table" then left, max = tonumber(m.FATIGUE), tonumber(m.FATIGUE_MAX) end
  if not (left and max) and type(P) == "table" and type(P.Player) == "table" then
    left, max = tonumber(P.Player.Fatigue), tonumber(P.Player.MaxFatigue)
  end
  if left and max and max > 0 then return math.floor(100 - left / max * 100 + 0.5) end
end

function I.onMSDP()
  local pct = I.msdpFatigue()
  if pct then setFatigue(pct) end
end

local reading = nil   -- what a `trans` block said, applied at its end
function I.line(l)
  if type(l) ~= "string" then return end

  local fat = l:match("^%[Pl: [^|]*|[^|]*| Fatigue: (%d+)%%")
  if fat then return setFatigue(tonumber(fat)) end

  local form = l:match("^You sit down and begin focused training on your (%a+) Form%.")
  if form then
    I.session, I.starting, I.readyAt = true, nil, nil
    I.sessionEnds = now() + I.SESSION
    I.form = key(form) or I.form
    return
  end
  local f, pct = l:match("^Your (%a+) Form mastery has increased to (%d+)%%")
  if f and key(f) then I.mastery[key(f)] = tonumber(pct); return end

  f = l:match("^You have achieved PERFECT mastery of your (%a+) Form!")
  if f and key(f) then
    I.mastery[key(f)] = 100
    if I.on and I.session then
      send("stand")                     -- ends the session now; the cooldown starts
      sessionOver()
      tempTimer(2, function() if I.on then I.read() end end)   -- the exact cooldown
      if I.target() then info("green", I.NAMES[key(f)] .. " Form mastered! " .. I.NAMES[I.target()] .. " Form next, after the cooldown.") end
    end
    return
  end
  local m, s = l:match("^Training complete! You cannot train again for (%d+):(%d+)%.")
  if m then sessionOver(tonumber(m) * 60 + tonumber(s)); return end
  m, s = l:match("^You must wait (%d+):(%d+) before you can train again%.")
  if m then I.starting, I.readyAt = nil, now() + tonumber(m) * 60 + tonumber(s); return end
  if l:find("^You feel ready to train your form again%.") then
    I.readyAt = nil
    return I.tick()
  end
  f = l:match("^You have already mastered your (%a+) Form at 100%%%.")
  if f and key(f) then I.mastery[key(f)], I.starting = 100, nil; return I.tick() end
  -- "Training interrupted at 66% complete. Cooldown: 5:00" (after "Your body is exhausted!")
  m, s = l:match("^Training interrupted at %d+%% complete%. Cooldown: (%d+):(%d+)")
  if m then
    local secs = tonumber(m) * 60 + tonumber(s)
    if I.session then sessionOver(secs) else I.readyAt = now() + secs end
    return
  end
  if l:find("^You revert to your natural True Form") then I.form = "true"; return end
  if l:find("^Your body is exhausted! You can no longer maintain your evolved form!") then
    I.form = "true"
    if I.session then sessionOver(); if I.on then tempTimer(2, function() if I.on then I.read() end end) end end
    return
  end
  f, pct = l:match("^You have unlocked the (%a+) Form! Starting at (%d+)%% mastery%.")
  if f and key(f) then I.mastery[key(f)], I.form = tonumber(pct), key(f); return end
  f, pct = l:match("^Form: (%a+) Form %((%d+)%% mastery%)")
  if f and key(f) then I.form, I.mastery[key(f)] = key(f), tonumber(pct); return end

  -- senzu
  if l:find("^You pluck the bean from") then I.lastSenzu = now(); return end
  if l:find("^You feel completely refreshed and strong again%.") then I.fatigue = 0; return end
  m = l:match("^You can not swallow a senzu bean again for (%d+) minutes?%.")
  if m then I.lastSenzu = now() - I.SENZU_EVERY + tonumber(m) * 60; return end
  if I.sleeping and l:find("^You wake") then I.sleeping = false; return end

  -- `trans`
  if l:find("^Icer Metamorphosis:") then reading = { mastery = {} }; return end
  if not reading then return end
  f = l:match("^%s*Current Form: (%a+) Form")
  if f then reading.form = key(f); return end
  f, pct = l:match("^%s+(%a+) Form:%s+(%d+)%%")
  if f and key(f) then reading.mastery[key(f)] = tonumber(pct); return end
  m, s = l:match("Training Active: (%d+):(%d+) remaining")
  if m then reading.active = tonumber(m) * 60 + tonumber(s); return end
  m, s = l:match("Training Cooldown: (%d+):(%d+) remaining")
  if m then reading.cooldown = tonumber(m) * 60 + tonumber(s); return end
  if l:find("^%s*Commands: transform") then
    for k, v in pairs(reading.mastery) do I.mastery[k] = v end
    if reading.form then I.form = reading.form end
    if reading.active then
      I.session, I.sessionEnds = true, now() + reading.active
      if I.form then I.at = I.at or I.spot(I.form) end   -- already training in the right room
    else
      I.session = false
    end
    if reading.cooldown then I.readyAt = now() + reading.cooldown
    elseif not reading.active then I.readyAt = nil end
    reading = nil
    I.reading = false
    if I.readTimer then killTimer(I.readTimer); I.readTimer = nil end
    I.tick()
  end
end

-- ---------------------------------------------------------------- `ift` command
I.HELP = {
  { "ift start",              "Train True, Golden and Black Form to 100%" },
  { "ift stop",               "Stop (a session already running carries on)" },
  { "ift status",             "Forms, session or cooldown, fatigue" },
  { "ift gravity on|off",     "adjust max in the Isolation Chamber for Black Form too (default off, saved)" },
  { "ift senzu <%>|off",      "Swallow a senzu mid-session at this fatigue % (default 80, saved)" },
  { "ift gumshoe on|off",     "Fit around Gumshoe's gum repeat cases (default on, saved)" },
  { "ift update",             "Update IcerTrain to the latest release" },
}

function I.help()
  cecho("\n<cyan>IcerTrain (ift):\n")
  for _, h in ipairs(I.HELP) do cecho(string.format("  <yellow>%-22s<white>%s\n", h[1], h[2])) end
  cecho(string.format("  <grey>black gravity: %s   senzu at: %s   gumshoe: %s\n", I.blackGravity and "on" or "off",
    I.senzuAt and (I.senzuAt .. "%") or "off", I.gumshoe and "on" or "off"))
end

function I.status()
  local parts = {}
  for _, f in ipairs(I.FORMS) do parts[#parts + 1] = I.NAMES[f] .. " " .. (I.mastery[f] and (I.mastery[f] .. "%") or "?") end
  local state
  if not I.on then state = "<grey>off"
  elseif I.gumPaused then state = "<cyan>away on a Gumshoe case"
  elseif I.session then state = "<green>training" .. (I.sessionEnds and (" (" .. mmss(I.sessionEnds - now()) .. " left)") or "")
  elseif I.sleeping then state = "<yellow>sleeping off fatigue"
  elseif I.readyAt and now() < I.readyAt then state = "<yellow>cooldown " .. mmss(I.readyAt - now())
  else state = "<green>starting a session" end
  info("white", state .. "<white>   " .. table.concat(parts, ", ") .. "   form: " .. (I.form and I.NAMES[I.form] or "?") ..
    "   fatigue: " .. (I.fatigue and (I.fatigue .. "%") or "?"))
end

function I.command(c, arg)
  c = c and c:lower()
  arg = arg and arg:lower()
  if c == "start" or c == "on" then I.start()
  elseif c == "stop" or c == "off" then I.stop()
  elseif c == "status" then I.status()
  elseif c == "gravity" and (arg == "on" or arg == "off") then
    I.blackGravity = arg == "on"; I.save()
    info("white", "Max gravity for Black Form: " .. arg)
  elseif c == "senzu" and (arg == "off" or tonumber(arg)) then
    I.senzuAt = arg ~= "off" and math.max(1, math.min(100, math.floor(tonumber(arg)))) or false
    I.save(); info("white", "Senzu mid-session: " .. (I.senzuAt and ("at " .. I.senzuAt .. "% fatigue") or "off"))
  elseif c == "gumshoe" and (arg == "on" or arg == "off") then
    I.gumshoe = arg == "on"; I.save()
    info("white", "Fit around Gumshoe's repeat cases: " .. arg)
  else I.help() end
end

-- ---------------------------------------------------------------- events
if type(registerNamedEventHandler) == "function" then
  registerNamedEventHandler("IcerTrain", "ift gumshoe starting", "gumshoe.repeat.starting", I.gumshoeStarting)
  registerNamedEventHandler("IcerTrain", "ift fatigue", "msdp.FATIGUE", function() I.onMSDP() end)
  registerNamedEventHandler("IcerTrain", "ift fatigue max", "msdp.FATIGUE_MAX", function() I.onMSDP() end)
  registerNamedEventHandler("IcerTrain", "ift gumshoe done", "gumshoe.repeat.done", I.gumshoeDone)
  registerNamedEventHandler("IcerTrain", "ift uninstall", "sysUninstallPackage", function(_, name)
    if name == "IcerTrain" then I.stop(true) end
  end)
end
