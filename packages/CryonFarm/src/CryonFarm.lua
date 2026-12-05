-- Farms the Confession of Cryon Frigidus (Zero Nexus hidden lab, Iceria). Type `cryon help`.
--
-- One run: `it innkeeper`, walk to the Research Facility and its dead-end Atrium (the access card
-- opens the Hidden Hallway), through the lab ring to the Incubation Chamber's trapdoor, down to the
-- Control Room, then the four chambers around it:
--   Pyrokinetic (NE)      extract, then out before the Fire Fields burn you
--   Electromagnetic (SE)  kill the four Electromagnetic Fields round the centre, then extract
--   Cryogenic (SW)        extract (it frees the citizen first)
--   Genetic (NW)          wait for "How..did...I..get here?", say kidnapped, smack citizen
-- and Cryon Frigidus hands over the confession. The citizens only come back with the respawn
-- (`uptime`), so it's one run per respawn; with the BossHelpers package it says when the next one is.
-- First it reads what you carry: no glacier glass, it buys one at SubZero Supplies; no syringe, it
-- asks the Mad Scientist (`say trust`); one of General Celcius's justice weapons skips the samples.
cryon = cryon or {}
local C = cryon

-- ---------------------------------------------------------------- settings
C.attack = C.attack or "fg f"        -- kills an Electromagnetic Field (the Elite that charges in dies to auto-combat)
C.stepTimeout = C.stepTimeout or 8   -- seconds to wait for each room
C.fightTimeout = C.fightTimeout or 90
C.checkTime = C.checkTime or 3       -- seconds to read inventory, materials, weapons and equipment
C.runs = C.runs or 0                 -- confessions this session

local function info(color, msg) cecho("\n<" .. color .. ">[cryon] " .. msg .. "\n") end

-- ---------------------------------------------------------------- the route
local function moves(list)
  local out = {}
  for _, m in ipairs(list) do out[#out + 1] = { dir = m[1], title = m[2] } end
  return out
end
local CW, FP, RA, HH, HL = "Commerce Way", "Frost Plaza", "Research Facility Atrium", "Hidden Hallway", "Hidden Laboratory"
local HI, PC, EC, CC, GC = "Hallway Intersection", "Pyrokinetic Mutation Chamber", "Electromagnetic Mutation Chamber",
  "Cryogenic Mutation Chamber", "Genetic Amplification Chamber"

local SHOP, INN = "SubZero Supplies", "Blizzards Edge Inn"

-- The route for one run. o.glass: buy a piece of glacier glass first; o.trust: ask the Mad
-- Scientist for a new syringe; o.justice: a justice weapon skips the three samples.
function C.buildRoute(o)
  o = o or {}
  C.ROUTE = {}
  local function add(step) C.ROUTE[#C.ROUTE + 1] = step end
  local function walk(list) for _, m in ipairs(moves(list)) do add(m) end end

  add({ check = true, label = "Checking what you carry" })
  add({ send = "it innkeeper", title = INN, label = "the Inn" })
  if o.glass then
    -- SubZero Supplies, two rooms off the Inn (the Icerian Clerk sells glacier glass)
    walk({ { "e", CW }, { "n", CW }, { "e", SHOP } })
    add({ buy = true, label = "Buying a piece of glacier glass (the frozen citizen needs it)" })
    walk({ { "w", CW }, { "s", CW }, { "w", INN } })
  end
  walk({ { "s", CW }, { "e", CW }, { "e", CW }, { "s", CW }, { "s", CW }, { "e", CW }, { "e", CW }, { "e", FP }, { "e", FP },
         { "n", "snow covered path" }, { "n", "Zero Nexus Research Facility" }, { "n", RA }, { "n", RA }, { "n", RA }, { "n", RA }, { "n", RA } })
  add({ title = HH, label = "the access card opens the Hidden Hallway" })        -- no command: it moves you
  walk({ { "e", HH }, { "e", HH }, { "e", HH }, { "e", HL }, { "s", HL }, { "s", HL }, { "e", HL }, { "e", HL }, { "e", HL },
         { "n", HL }, { "n", HL }, { "e", "Incubation Chamber" } })
  add({ title = HL, label = "the trapdoor drops you into the lower lab" })       -- no command: the trapdoor
  walk({ { "e", HL }, { "e", HL }, { "e", HL }, { "e", HL }, { "d", "Control Room" } })
  if o.justice then
    -- a justice weapon from General Celcius: straight to the Genetic chamber (north, then west)
    walk({ { "n", "Hallway" }, { "n", "Hallway" }, { "n", HI }, { "w", "Entrance to the " .. GC }, { "w", GC }, { "w", GC } })
    add({ genetic = true, label = "the justice weapon skips the samples: the last citizen and the confession" })
    return C.ROUTE
  end
  if o.trust then add({ trust = true, label = "No syringe: asking the Mad Scientist for one" }) end
  -- Pyrokinetic: up the north hallway, east into the chamber, the citizen is in the centre
  walk({ { "n", "Hallway" }, { "n", "Hallway" }, { "n", HI }, { "e", "Entrance to the " .. PC }, { "e", PC }, { "e", PC } })
  add({ extract = true, label = "Pyrokinetic sample" })
  -- out south, down the east side into the Electromagnetic chamber
  walk({ { "s", PC }, { "s", "Entrance to the " .. PC }, { "s", HI }, { "s", "Entrance to the " .. EC }, { "s", EC } })
  add({ field = true })
  walk({ { "e", EC }, { "s", EC } })
  add({ field = true })
  walk({ { "s", EC }, { "w", EC } })
  add({ field = true })
  walk({ { "w", EC }, { "n", EC } })
  add({ field = true })
  walk({ { "e", EC } })
  add({ extract = true, label = "Electromagnetic sample" })
  -- west along the south side into the Cryogenic chamber
  walk({ { "w", EC }, { "w", "Entrance to the " .. EC }, { "w", HI }, { "w", "Entrance to the " .. CC }, { "w", CC }, { "w", CC } })
  add({ extract = true, label = "Cryogenic sample" })
  -- north up the west side into the Genetic Amplification chamber
  walk({ { "n", CC }, { "n", "Entrance to the " .. CC }, { "n", HI }, { "n", "Entrance to the " .. GC }, { "n", GC }, { "n", GC } })
  add({ genetic = true, label = "the last citizen and the confession" })
  return C.ROUTE
end
C.buildRoute()

-- ---------------------------------------------------------------- state
C.active = false
C.step = C.step or 1
C.doneUntil = C.doneUntil or nil   -- epoch of the respawn after the last confession
C.gen = C.gen or 0

-- ---------------------------------------------------------------- waiting
local W
local function clearWait()
  if W and W.timer then killTimer(W.timer) end
  W = nil
end
local function expect(pats, timeout, cb)
  clearWait()
  local w = { pats = pats, cb = cb }
  W = w
  w.timer = tempTimer(timeout, function() if W == w then W = nil; cb("timeout") end end)
end
local function check(s, signal)
  if not W then return end
  for _, p in ipairs(W.pats) do
    local hit
    if signal then hit = p[1] == "@" .. s else hit = p[1]:sub(1, 1) ~= "@" and s:find(p[1], 1, p.plain) end
    if hit then
      local w = W
      clearWait()
      return w.cb(p[2])
    end
  end
end
local function later(delay, fn)
  local gen = C.gen
  tempTimer(delay, function() if C.active and C.gen == gen then fn() end end)
end

-- ---------------------------------------------------------------- reading the game
local prev
C.arrivals = {}
function C.line(l)
  l = l:gsub("%s+$", "")
  -- a room: its title is the line before "Status:"
  if l:find("^Status:  ") and prev and prev ~= "" then
    C.room = prev:gsub("^%s+", "")
    C.fieldHere = false
    C.arrivals[#C.arrivals + 1] = C.room
    C.roomSeq = (C.roomSeq or 0) + 1
    tempTimer(0.3, function() check("room", true) end)
    if C.batchN and #C.arrivals == C.batchN then tempTimer(0.3, function() check("batch", true) end) end
  end
  if l:find("^An Electromagnetic Field is blocking the path") then C.fieldHere = true end
  if l:find("gives you Confession of Cryon Frigidus") then C.got = true end
  if C.checking then C.checking[#C.checking + 1] = l:lower() end
  prev = l
  check(l)
end

-- ---------------------------------------------------------------- running the route
local function stop(why, color)
  C.active = false
  C.gen = C.gen + 1
  clearWait()
  info(color or "red", why .. (C.step <= #C.ROUTE and (" (at step " .. C.step .. ")") or ""))
end

local BLOCKED = "^Alas, you cannot go that way"

local nextStep
local function arrive(step, since)
  since = since or C.roomSeq or 0     -- only a room shown after this counts (not one from the last batch)
  local pats = { { "@room", "room" }, { BLOCKED, "blocked" }, { "^You can't do that while fighting", "fighting" },
                 { "^You are fighting", "fighting" } }
  expect(pats, C.stepTimeout, function(k)
    if k == "room" and (C.roomSeq or 0) <= since then return arrive(step, since) end
    if k == "room" and C.room == step.title then return nextStep() end
    if k == "room" then return stop("Expected " .. step.title .. " but ended up in " .. tostring(C.room)) end
    stop("Couldn't reach " .. step.title .. " (" .. k .. ")")
  end)
end

-- A run of moves goes out at once (like n;;n;;e); every room that comes back is checked
local function walkBatch()
  local from, dirs, titles = C.step, {}, {}
  while C.ROUTE[from + #dirs] and C.ROUTE[from + #dirs].dir do
    local m = C.ROUTE[from + #dirs]
    dirs[#dirs + 1], titles[#titles + 1] = m.dir, m.title
  end
  C.arrivals, C.batchN = {}, #dirs
  local args = {}
  for _, d in ipairs(dirs) do args[#args + 1] = d end
  args[#args + 1] = false
  local unpackArgs = unpack or table.unpack
  sendAll(unpackArgs(args))
  expect({ { "@batch", "done" }, { BLOCKED, "blocked" }, { "^You can't do that while fighting", "fighting" },
           { "^You are fighting", "fighting" } }, C.stepTimeout + #dirs * 0.5, function(k)
    C.batchN = nil
    for i, want in ipairs(titles) do
      if C.arrivals[i] ~= want then
        C.step = from + i - 1
        if k ~= "done" and not C.arrivals[i] then return stop("Couldn't reach " .. want .. " (" .. k .. ")") end
        return stop("Expected " .. want .. " but ended up in " .. tostring(C.arrivals[i]))
      end
    end
    C.step = from + #dirs - 1
    nextStep()
  end)
end

-- What you carry, from `inventory`, `materials`, `weapons` and `equipment`
C.ITEMS = {
  justice = "frostbane %a+ of justice",   -- General Celcius's justice weapons (Sword, Mace, Blade, Fists, Whip, Staff, Cannon, Claws)
  glass = "a piece of glacier glass",     -- the frozen citizen needs it (SubZero Supplies sells it)
  syringe = "needleless syringe",         -- for extract; the Mad Scientist gives a new one for `say trust`
  emblem = "frostbite gang emblem",       -- AutoQuest carries it loose before it goes in
}
function C.carrying(lines)
  local have = {}
  for _, l in ipairs(lines) do
    for k, pat in pairs(C.ITEMS) do
      if l:find(pat, 1, k ~= "justice") then have[k] = true end
    end
  end
  return have
end

local function runStep(step)
  if step.label then info("cyan", step.label) end
  if step.check then
    C.checking = {}
    for _, c in ipairs({ "inventory", "materials", "weapons", "equipment" }) do send(c, false) end
    return later(C.checkTime, function()
      local have = C.carrying(C.checking)
      C.checking = nil
      C.have = have
      if not have.emblem then
        info("yellow", "No FrostBite Gang Emblem in your inventory. AutoQuest carries it loose to get in: " ..
          "if the Hidden Hallway doesn't open, take it out of your bag")
      end
      if have.justice then info("cyan", "You carry a justice weapon: no samples needed, straight to the Genetic chamber") end
      C.buildRoute({ justice = have.justice, glass = not have.justice and not have.glass,
                     trust = not have.justice and not have.syringe })
      nextStep()
    end)
  end
  if step.buy then
    -- unconfirmed: the purchase lines are AutoQuest's (the shop list itself is from our log)
    send("buy glacier", false)
    return expect({ { "You now have a piece of glacier glass", "ok", plain = true },
                    { "afford that", "poor", plain = true }, { "You are too poor", "poor", plain = true },
                    { "I don't stock that item", "none", plain = true } }, 15, function(k)
      if k == "poor" then return stop("Not enough zenni for a piece of glacier glass") end
      if k == "none" then return stop("SubZero Supplies has no glacier glass") end
      if k ~= "ok" then return stop("Couldn't buy a piece of glacier glass") end
      later(0.5, nextStep)
    end)
  end
  if step.trust then
    -- unconfirmed: AutoQuest waits for the Mad Scientist's answer to mention the syringe
    send("say trust", false)
    return expect({ { "[Ss]yringe", "ok" } }, 20, function(k)
      if k ~= "ok" then return stop("The Mad Scientist didn't give you a syringe (say trust)") end
      send("get syringe", false)    -- in case he drops it
      later(1, nextStep)
    end)
  end
  if step.send then send(step.send, false); return arrive(step) end
  if step.dir then return walkBatch() end
  if step.title then return arrive(step) end

  if step.field then
    if not C.fieldHere then return nextStep() end
    send(C.attack, false)
    return expect({ { "Electromagnetic Field blocking the path to the Kidnapped Icerian Citizen weakens", "ok" },
                    { "Electromagnetic Field blocking the path to the Kidnapped Icerian Citizen shatters", "ok" } },
      C.fightTimeout, function(k)
        if k ~= "ok" then return stop("The Electromagnetic Field didn't go down (is `cryon attack` right? now: " .. C.attack .. ")") end
        later(1.5, nextStep)    -- let the round finish before moving
      end)
  end

  if step.extract then
    send("extract", false)
    -- unconfirmed: "shatters to dust" (frozen citizen) and "combusts" (burning citizen) are AutoQuest's
    return expect({ { "collects a sample", "ok" }, { "shatters to dust", "dust" }, { "combusts", "burnt" } }, 30, function(k)
      if k == "dust" then return stop("The frozen citizen shattered to dust: no sample (carry a piece of glacier glass). It comes back with the respawn") end
      if k == "burnt" then return stop("The burning citizen combusted: no sample. It comes back with the respawn") end
      if k ~= "ok" then return stop("No sample collected - the citizens come back with the respawn") end
      later(0.5, nextStep)
    end)
  end

  if step.genetic then
    C.got = false
    return expect({ { "How..did...I..get here?", "ask", plain = true } }, 60, function(k)
      if k ~= "ask" then return stop("The last citizen never asked how he got here") end
      send("say kidnapped", false)
      expect({ { "begins to pass out", "smack" } }, 60, function(k2)
        if k2 ~= "smack" then return stop("The citizen never passed out") end
        send("smack citizen", false)
        -- "here it is again" also means you have the confession (unconfirmed alone: AutoQuest accepts it)
        expect({ { "gives you Confession of Cryon Frigidus", "ok" }, { "here it is again", "ok", plain = true } }, 15, function(k3)
          if k3 ~= "ok" then return stop("No confession after the smack") end
          later(1, nextStep)
        end)
      end)
    end)
  end
end

nextStep = function()
  if not C.active then return end
  C.step = C.step + 1
  local step = C.ROUTE[C.step]
  if step then return runStep(step) end
  C.runs = C.runs + 1
  C.active = false
  local left = C.respawnIn()
  C.doneUntil = left and (getEpoch() + left) or nil
  info("green", ("Confession #%d. Done"):format(C.runs) ..
    (left and (" - next run after the respawn, in " .. C.fmt(left)) or " - next run after the respawn (uptime)"))
end

-- Seconds to the next respawn, from the BossHelpers package when it's installed
function C.respawnIn()
  local bt = rawget(_G, "BossHelpers") or rawget(_G, "BossTimer")
  local left = bt and bt.remaining and bt.remaining()
  if left and left > 0 then return left end
end

function C.fmt(secs)
  secs = math.floor(secs)
  return secs >= 60 and (math.floor(secs / 60) .. "m " .. (secs % 60) .. "s") or (secs .. "s")
end

function C.start(force, from)
  if C.active then return info("yellow", "Already running (cryon stop to stop)") end
  if not force and not from and C.doneUntil and getEpoch() < C.doneUntil then
    return info("yellow", "Already farmed this respawn: the citizens are back in " .. C.fmt(C.doneUntil - getEpoch()) ..
      ". cryon start force to go anyway")
  end
  C.active = true
  C.gen = C.gen + 1
  C.step = (from or 1) - 1
  info("green", "Farming the confession. cryon stop stops")
  nextStep()
end

function C.stop() if C.active then stop("Stopped", "yellow") else info("white", "Not running") end end

-- ---------------------------------------------------------------- `cryon` alias
C.HELP = {
  { "cryon start [force]",  "From anywhere: it innkeeper, the lab, the four samples, the confession (force: even if done this respawn)" },
  { "cryon stop",           "Stop" },
  { "cryon resume",         "Carry on from where it stopped (fix things by hand first, then resume)" },
  { "cryon attack <cmd>",   "What kills an Electromagnetic Field (now: " .. C.attack .. ")" },
  { "cryon status",         "Where it is, confessions this session" },
  { "cryon update",         "Update CryonFarm to the latest release" },
}

function C.help()
  cecho("\n<cyan>Confession of Cryon Frigidus:\n")
  for _, h in ipairs(C.HELP) do cecho(("  <yellow>%-20s<white>%s\n"):format(h[1], h[2])) end
end

function C.command(c, arg)
  if c == nil or c == "help" then C.help()
  elseif c == "start" then C.start(arg == "force")
  elseif c == "stop" then C.stop()
  elseif c == "resume" then
    if C.active then return info("yellow", "Already running") end
    C.start(true, math.max(C.step, 1))
  elseif c == "attack" and arg then C.attack = arg; info("white", "Fields are attacked with: " .. arg)
  elseif c == "status" then
    local s = C.ROUTE[C.step]
    info("white", (C.active and "Running" or "Stopped") .. ", step " .. C.step .. "/" .. #C.ROUTE ..
      (s and s.title and (" (" .. s.title .. ")") or "") .. ", " .. C.runs .. " confession(s) this session, attack: " .. C.attack)
    if C.doneUntil and getEpoch() < C.doneUntil then info("white", "Citizens back in " .. C.fmt(C.doneUntil - getEpoch())) end
  else info("yellow", "Unknown command '" .. tostring(c) .. "'. Type cryon help") end
end
