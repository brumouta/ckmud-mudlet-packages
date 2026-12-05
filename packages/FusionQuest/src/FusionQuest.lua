-- FusionQuest: the West Capital questline that ends in the Metamoran fusion dance. Type `fus help`.
-- Chief Doberman's exploding capsules -> the Red Ribbon factory under Bay 9 -> Androids 13-15 ->
-- Bulma: Sixteen's parts, the air monitors, the drain gas -> Sixteen's birds -> Tongari Tower
-- (four ghost valves, Hatchiyack) -> Dr. Briefs' recording -> Somen -> King Kai -> the dance drills.
-- Every stage starts with a pursue or the trip to West Capital, so `fus start` picks up where it stopped.
fus = fus or {}
local F = fus

F.attack    = F.attack or "k"      -- "<attack> <keyword>" on quest enemies
F.benchWait = F.benchWait or 185   -- seconds Bulma needs at her bench ("three minutes")
F.otherworld = F.otherworld or "recall;fly;fly"  -- King Kai's planet, then up above it, for the survey
F.stage     = F.stage or "case"
local FILE = (type(getMudletHomeDir) == "function" and getMudletHomeDir() or ".") .. "/fusionquest.lua"

local function info(color, msg) cecho("\n<" .. color .. ">[fus] " .. msg .. "\n") end
local function clock() return type(getEpoch) == "function" and getEpoch() or os.time() end
local function save()
  if type(table.save) == "function" then
    pcall(table.save, FILE, { attack = F.attack, stage = F.stage, benchWait = F.benchWait, otherworld = F.otherworld,
                              airUntil = F.airUntil })
  end
end
do
  local t = {}
  if type(table.load) == "function" and io.open(FILE) then pcall(table.load, FILE, t) end
  for _, k in ipairs({ "attack", "stage", "benchWait", "otherworld", "airUntil" }) do if t[k] then F[k] = t[k] end end
end

-- ---------------------------------------------------------------- step builders
local function walk(list)   -- { "w", "Room", "w", "Room", ... }
  local out = {}
  for i = 1, #list, 2 do out[#out + 1] = { go = list[i], room = list[i + 1] } end
  return out
end
local function rep(dir, room, n)
  local out = {}
  for _ = 1, n do out[#out + 1] = dir; out[#out + 1] = room end
  return out
end
local function cat(...)
  local out = {}
  for _, t in ipairs({ ... }) do
    if t.go or t.cmd or t.pursue or t.fight or t.wait or t.travel or t.special or t.delay or t.send then out[#out + 1] = t
    else for _, s in ipairs(t) do out[#out + 1] = s end end
  end
  return out
end
local function cmd(c, ok, extra)
  local s = { cmd = c, ok = type(ok) == "table" and ok or { ok } }
  for k, v in pairs(extra or {}) do s[k] = v end
  return s
end
local function pursue(who, extra) local s = { pursue = who }; for k, v in pairs(extra or {}) do s[k] = v end; return s end
local function fight(kw, dead, timeout) return { fight = kw, dead = dead, timeout = timeout or 300 } end
local function seen(text, timeout) return { wait = text, timeout = timeout or 15 } end
local function concat(...)
  local out = {}
  for _, t in ipairs({ ... }) do for _, x in ipairs(t) do out[#out + 1] = x end end
  return out
end

-- ---------------------------------------------------------------- the routes (from the game logs)
local GATE_TO_MARKET = { "w", "Eastside Avenue at the Gate", "w", "Market Stairs Lane", "w", "Top of the Market Stairs",
  "d", "Bottom of the Market Stairs", "w", "Lantern Lane", "w", "Market Square", "w", "Market Square Garden" }
local GATE_TO_BAY9 = { "w", "Eastside Avenue at the Gate", "s", "Eastside Avenue", "s", "Eastside Avenue",
  "w", "Eastside Avenue", "s", "Eastside Avenue", "s", "Eastside Avenue", "s", "University Boulevard",
  "e", "Warehouse Row", "e", "Warehouse Row", "e", "Warehouse Row", "e", "Loading Yard", "e", "Warehouse Bay 9" }
local GATE_TO_GENERATOR = { "w", "Eastside Avenue at the Gate", "n", "Eastside Avenue", "n", "Eastside Avenue",
  "e", "Back Alley", "n", "Back Alley", "n", "Alley by the Manhole", "d", "Below the Manhole",
  "e", "Storm Drain", "e", "Storm Drain", "e", "Storm Drain Junction", "e", "Storm Drain", "e", "Storm Drain",
  "s", "Overflow Weir", "s", "Settling Basin", "e", "Settling Basin", "e", "Generator Chamber" }
-- Dr. Briefs' Laboratory -> Plaza Fountain (west gallery, concourse, front gate, Capsule Corp Avenue)
local LAB_TO_FOUNTAIN = concat(rep("e", "Capsule Corp West Gallery", 6), { "e", "Concourse Lift Lobby",
  "s", "Concourse, West Arc", "s", "Concourse, West Arc", "s", "Concourse, South Arc" },
  rep("e", "Concourse, South Arc", 3), rep("n", "Concourse, East Arc", 3),
  { "e", "Capsule Corp Front Gate" }, rep("e", "Capsule Corp Avenue", 2), { "e", "Plaza Fountain" })
-- Plaza Fountain -> Dream Land's fountain plaza (east to the gate, up the sky lift)
local FOUNTAIN_TO_DREAMLAND = concat(rep("e", "Capsule Corp Avenue", 3), { "e", "Westside and Capsule Corp Avenue" },
  rep("e", "Dream Land Parkway", 5), { "e", "Dream Land Gate" }, rep("u", "Sky Lift", 4), { "u", "Dream Land Fountain Plaza" })
local DREAMLAND_TO_HOSPITAL = concat(rep("d", "Sky Lift", 4), { "d", "Dream Land Gate" },
  rep("w", "Dream Land Parkway", 5), { "w", "Westside and Capsule Corp Avenue",
  "n", "Westside Avenue", "n", "Westside Avenue", "e", "Westside Avenue", "n", "Westside Avenue", "n", "Westside Avenue",
  "n", "Northgate Avenue" }, rep("e", "Northgate Avenue", 5),
  { "n", "Hospital Drive", "n", "Hospital Drive", "n", "Wukong Hospital Lobby", "n", "Outpatient Hall", "n", "Garden Court" })
local HOSPITAL_TO_QUAD = concat({ "s", "Outpatient Hall", "s", "Wukong Hospital Lobby", "s", "Hospital Drive",
  "s", "Hospital Drive", "s", "Northgate Avenue" }, rep("w", "Northgate Avenue", 5),
  { "s", "Westside Avenue", "s", "Westside Avenue", "s", "Westside Avenue", "w", "Westside Avenue", "s", "Westside Avenue",
    "s", "Westside and Capsule Corp Avenue", "s", "Westside Avenue", "s", "Westside Avenue", "e", "Westside Avenue",
    "s", "Westside Avenue", "s", "Westside Avenue", "s", "University Boulevard" }, rep("e", "University Boulevard", 5),
  { "s", "University Plaza", "s", "West University Gate", "s", "North Quad" })
local WORKSHOP_TO_NORTH_HALL = { "e", "Capsule Corp Residence Hall", "n", "Capsule Corp Residence Hall", "n", "Capsule Corp North Hall" }
F.ROUTES = { GATE_TO_MARKET = GATE_TO_MARKET, GATE_TO_BAY9 = GATE_TO_BAY9, GATE_TO_GENERATOR = GATE_TO_GENERATOR,
  LAB_TO_FOUNTAIN = LAB_TO_FOUNTAIN, FOUNTAIN_TO_DREAMLAND = FOUNTAIN_TO_DREAMLAND,
  DREAMLAND_TO_HOSPITAL = DREAMLAND_TO_HOSPITAL, HOSPITAL_TO_QUAD = HOSPITAL_TO_QUAD }

-- "already done" answers (from AutoQuest, not in our logs yet) count as done, so a stage can be run again
local CRATE = { "You peel back a price sticker", "You have already found the red star in this crate." }
local FREE = { "You snap the chain off the bench.", "You again.", "Still here, still calm.", "Go! The booth!",
  "The lines are dead, thanks to you." }
local PANEL = { "Four zeroes", "You punch in", "The conveyor groans, slows and stops.", "The panel accepts it",
  "This line is already dead." }
local MONITOR = { "You thumb the little screen awake.", "You have already sent this monitor" }
local SEARCH = { "Under a tarp stamped with a red star", "You already found what was in this crate." }
local VALVE = { "The stairs up clear", "The way to the machine floor is open", "The valve is already shut tight." }
local LISTEN = { "Sixteen nods once", "The birds are enough." }

-- Tongari Tower, from the lobby up to the machine floor (also walked backwards to throw a new capsule)
local TOWER = {
  { "u", "Tower Stairwell, First Floor", "e", "Gassed Offices", "n", "Upper Stairs, First Floor",
    "w", "Gassed Offices", "w", "Valve Room, First Floor" },
  { "e", "Gassed Offices", "e", "Upper Stairs, First Floor", "u", "Tower Stairwell, Second Floor",
    "s", "Records Stacks", "w", "Server Room", "w", "Valve Room, Second Floor" },
  { "e", "Server Room", "e", "Records Stacks", "n", "Tower Stairwell, Second Floor", "w", "Records Stacks",
    "w", "Upper Stairs, Second Floor", "u", "Tower Stairwell, Third Floor", "e", "Executive Hall",
    "s", "Valve Room, Third Floor" },
  { "n", "Executive Hall", "e", "Upper Stairs, Third Floor", "u", "Tower Stairwell, Fourth Floor",
    "w", "Tank Farm", "s", "Valve Room, Fourth Floor" },
  { "n", "Tank Farm", "w", "Upper Stairs, Fourth Floor", "u", "Machine Floor Landing",
    "e", "Destron Control Gallery", "s", "The Machine Floor" },
}
-- tower walks are remembered, so fus can walk back down to the door
local function twalk(list) local out = walk(list); for _, s in ipairs(out) do s.tower = true end; return out end
local AIR_VALVE, AIR_MACHINE = 960, 600   -- seconds of clean air wanted before a valve ghost / Hatchiyack (AutoQuest)
local function ghost(kw, dead) return cat({ special = "air", need = AIR_VALVE }, { fight = kw, dead = dead, timeout = 300, react = "ghost" }) end

-- ---------------------------------------------------------------- the stages
F.STAGES = {
  { "case", "Chief Doberman's exploding capsules: take the case file", {
    { travel = "westcapital", unless = "West Capital" },
    pursue("doberman"),
    cmd("say case", { "The chief hands you a thin case file.", "It is all in the case file." }, { timeout = 25 }) } },
  { "crates", "Inspect the three crates in the Underground Market", cat(
    { travel = "westcapital" }, walk(GATE_TO_MARKET),
    walk({ "n", "Market Square", "n", "North Stalls" }), cmd("inspect crate", CRATE),
    walk({ "s", "Market Square", "s", "Market Square Garden", "w", "Market Square", "w", "Smugglers' Corner" }), cmd("inspect crate", CRATE),
    walk({ "e", "Market Square", "e", "Market Square Garden", "s", "Market Square", "s", "South Stalls" }),
    cmd("inspect crate", { "The same red star, all three crates", "You have already found the red star in this crate." }, { timeout = 10 })) },
  { "courier", "Up the market stairs: the courier", cat(
    walk({ "n", "Market Square", "n", "Market Square Garden", "e", "Market Square", "e", "Lantern Lane",
           "e", "Bottom of the Market Stairs", "u", "Top of the Market Stairs", "e", "Market Stairs Lane" }),
    fight("courier", "a nervous courier is dead!")) },
  { "factory", "Bay 9: the foreman, the lift, three engineers and three panels", cat(
    { travel = "westcapital" }, walk(GATE_TO_BAY9),
    { fight = "foreman", dead = "the Bay 9 foreman is dead!", spawn = "The Bay 9 foreman", timeout = 300 },
    -- no key card for the lift: fight the foreman for it, or wait for him to come back (AutoQuest's lines)
    { go = "d", room = "Lift Bottom", retry = { ["Beat him for it."] = 0, ["He is back in Bay 9 within twenty minutes."] = 600 },
      retryFight = { fight = "foreman", dead = "the Bay 9 foreman is dead!", timeout = 300 } },
    walk({ "s", "Assembly Line B" }), cmd("free engineer", FREE),
    walk({ "e", "Assembly Line C" }), cmd("free engineer", FREE),
    walk({ "s", "Assembly Line C", "s", "Line C Control Booth" }), cmd("shut panel", PANEL),
    walk({ "n", "Assembly Line C", "w", "Assembly Line B", "s", "Line B Control Booth" }), cmd("shut panel", PANEL),
    walk({ "n", "Assembly Line B", "n", "Assembly Line B", "w", "Assembly Line A" }), cmd("free engineer", FREE),
    walk({ "s", "Assembly Line A", "s", "Line A Control Booth" }), cmd("shut panel", { "All three lines are dead.", "This line is already dead." }, { timeout = 10 })) },
  { "androids", "The Core: pull the breaker, Androids 15, 14 and 13", cat(
    walk({ "n", "Assembly Line A", "e", "Assembly Line B", "s", "Line B Control Booth", "s", "Back Corridor",
           "s", "Core Antechamber", "s", "The Core" }),
    cmd("pull breaker", { "hauls the main breaker down", "The breaker is already thrown." },
        { skip = "already scrap on your file", bad = "The breaker is still cooling." }),
    { fight = "android", dead = "Super Android 13 is dead!", timeout = 900, core = true }) },
  { "doberman", "Report to Chief Doberman", {
    pursue("doberman"), seen("stamps your case file CLOSED", 20) } },
  { "bulma", "Bulma: ask about Sixteen and the air", {
    pursue("bulma"), cmd("say sixteen", "Three crates of his parts", { timeout = 20 }),
    cmd("say air", "Ask him about the air", { timeout = 20 }) } },
  { "air", "Dr. Briefs: read the four air monitors", cat(
    pursue("dr briefs"), cmd("say air", "Read each one and the numbers will come straight here.", { timeout = 30 }),
    walk(LAB_TO_FOUNTAIN), cmd("read monitor", MONITOR),
    walk(FOUNTAIN_TO_DREAMLAND), cmd("read monitor", MONITOR),
    walk(DREAMLAND_TO_HOSPITAL), cmd("read monitor", MONITOR),
    walk(HOSPITAL_TO_QUAD), cmd("read monitor", MONITOR)) },
  { "parts", "Search Bay 9's storage for Sixteen's three parts", cat(
    { travel = "westcapital" }, walk(GATE_TO_BAY9),
    walk({ "d", "Lift Bottom", "e", "Gallery Catwalk", "e", "Gallery Catwalk", "e", "Gallery Catwalk",
           "n", "Capsule Storage", "n", "Capsule Vault" }), cmd("search", SEARCH),
    walk({ "s", "Capsule Storage" }), cmd("search", SEARCH),
    walk({ "s", "Gallery Catwalk", "w", "Gallery Catwalk", "w", "Gallery Catwalk", "w", "Lift Bottom",
           "s", "Assembly Line B", "s", "Assembly Line B", "s", "Line B Control Booth", "s", "Back Corridor",
           "e", "Back Corridor", "e", "Boiler Room", "s", "Tool Crib" }), cmd("search", SEARCH)) },
  { "gas", "Bulma's mask, the drain under Eastside Avenue, the war drone, a sample", cat(
    pursue("bulma"), cmd("say gas", "pushes a mask capsule into your hands", { timeout = 25 }),
    { travel = "westcapital" }, walk(GATE_TO_GENERATOR),
    { fight = "drone", dead = "a Tuffle war drone is dead!", spawn = "war drone", timeout = 300, react = "drone" },
    cmd("collect sample", { "You cap a vial", "You cap another vial", "You pry loose another scrap" }),
    pursue("bulma"), seen("Bulma takes the vial", 20)) },
  { "bench", "Wait for Bulma's bench: Sixteen wakes, Capsule 211", { pursue("bulma"), { special = "bench" } } },
  { "birds", "Listen with Sixteen: the Briefs garden, the Plaza Garden, Dream Land", cat(
    pursue("bulma"), walk(WORKSHOP_TO_NORTH_HALL), walk(rep("w", "Capsule Corp North Hall", 4)),
    walk({ "n", "Briefs Family Garden" }), cmd("listen", LISTEN),
    pursue("dr briefs"), walk(LAB_TO_FOUNTAIN), walk({ "n", "West Capital Plaza", "e", "Plaza Garden" }), cmd("listen", LISTEN),
    walk({ "w", "West Capital Plaza", "s", "Plaza Fountain" }), walk(FOUNTAIN_TO_DREAMLAND),
    cmd("listen", { "I remember where it is", "The birds are enough." }, { timeout = 15 })) },
  { "tower", "Tongari Tower: Capsule 211, four ghost valves, Hatchiyack", cat(
    pursue("raichi", { ok = { "Your path is blocked", "You have successfully tracked down Dr. Raichi", "You're already in the same room!!" }, settle = 3 }),
    { special = "intower" },
    { special = "throw" },
    { go = "n", room = "Tongari Tower Lobby", already = true },
    twalk(TOWER[1]), ghost("turles", "Ghost Turles is dead!"), cmd("shut valve", VALVE),
    twalk(TOWER[2]), ghost("slug", "Ghost Lord Slug is dead!"), cmd("shut valve", VALVE),
    twalk(TOWER[3]), ghost("cooler", "Ghost Cooler is dead!"), cmd("shut valve", VALVE),
    twalk(TOWER[4]), ghost("frieza", "Ghost Frieza is dead!"), cmd("shut valve", VALVE),
    twalk(TOWER[5]), { special = "air", need = AIR_MACHINE },
    { fight = "hatchiyack", dead = { "Full Power Hatchiyack is dead!", "The purple haze in the tower starts, at last, to clear." },
      timeout = 900, react = "hatchiyack" },
    { send = "get all" }) },
  { "report", "Tell Bulma about the tower", cat(
    pursue("bulma"), walk({ "e", "Capsule Corp Residence Hall", "w", "Bulma's Workshop" }),
    seen("Dad's Blueprint Archive, through the west gallery", 20)) },
  { "archive", "Dr. Briefs' Blueprint Archive: watch Goku's recording", cat(
    pursue("dr briefs"), walk({ "e", "Capsule Corp West Gallery", "n", "Blueprint Archive" }),
    cmd("watch", { "A small capsule earpiece is taped under the screen", "The recording cuts out" }, { timeout = 20 })) },
  { "somen", "Somen at the Otherworld Tournament Arena", {
    { travel = "otherworld" }, seen("The steps are easy", 20) } },
  { "kaikai", "King Kai: laugh at the joke, then the first dance", {
    { special = "tokai" }, { special = "kaikai" } } },
  { "gravity", "The gravity room drill", {
    { travel = "westcapital" }, pursue("vegeta"), { go = "e", room = "Gravity Room South" },
    { special = "drill", done = "Now the hangar" } } },
  { "hangar", "The hangar drill, opposite Sixteen", cat(
    pursue("bulma"), walk(WORKSHOP_TO_NORTH_HALL), walk(rep("e", "Capsule Corp North Hall", 4)),
    walk({ "n", "Capsule Corp Hangar" }), { special = "drill", done = "That is it. That is the dance." }) },
  { "done", "Fuse with another player (10 billion base PL, knows the dance), then walk into Bulma's workshop fused", {} },
  -- Bulma: "It WORKS." then "Walk in on your own and I will settle up." (AutoQuest's lines); F.line moves on to this stage
  { "settle", "Split the fusion, then walk into Bulma's workshop on your own to settle up", cat(
    pursue("bulma"), walk({ "e", "Capsule Corp Residence Hall", "w", "Bulma's Workshop" })) },
}
local INDEX = {}
for i, s in ipairs(F.STAGES) do INDEX[s[1]] = i end

-- ---------------------------------------------------------------- what the game is showing
local run = {}
local here = { room = nil, prev = nil, combat = false, target = false }
F.here = here

local function setTimer(secs, fn)
  if run.timer then killTimer(run.timer) end
  run.timer = tempTimer(secs, function() run.timer = nil; if run.active then fn() end end)
end
local function stopTimer() if run.timer then killTimer(run.timer); run.timer = nil end end
-- a second timer that doesn't replace the step's timeout (the core fight's flee)
local function later(secs, fn)
  if run.later then killTimer(run.later) end
  run.later = tempTimer(secs, function() run.later = nil; if run.active then fn() end end)
end

function F.stop(quiet)
  local was = run.active
  stopTimer(); if run.later then killTimer(run.later) end
  run = {}
  if was and not quiet then info("yellow", "Stopped (stage " .. F.stage .. "; `fus start` carries on)") end
end
local function fail(msg) local st = F.stage; F.stop(true); info("red", msg .. " - stopped at stage " .. st .. " (`fus start` tries it again)") end

local function matchAny(l, list)
  if type(list) == "string" then list = { list } end
  for _, p in ipairs(list or {}) do if l:find(p, 1, true) then return p end end
end

local nextStep, startStage

-- wait for a line (handler returns true when the step is done); lines since the step began count too
local function waitFor(what, secs, handler, onTimeout)
  run.handler = handler
  run.waiting = what
  for i = run.mark or 1, #run.lines do
    if run.handler ~= handler then return end
    if handler(run.lines[i]) then return end
  end
  setTimer(secs, onTimeout or function() fail("Timed out waiting for " .. what) end)
end
local function done() run.handler = nil; stopTimer(); nextStep() end
-- put steps in right after the current one
local function insert(steps) for k = #steps, 1, -1 do table.insert(run.steps, run.i + 1, steps[k]) end end
local OPP = { n = "s", s = "n", e = "w", w = "e", u = "d", d = "u" }

-- ---------------------------------------------------------------- fight reactions (all from AutoQuest, not in our logs yet)
F.REACT = {}
function F.REACT.drone()
  return function(l) if l:find("It is about to spray raw gas: cover your face!", 1, true) then return "cover" end end
end
function F.REACT.ghost()
  return function(l)
    if matchAny(l, { "shut the valve before he eats it.", "It is feeding on the gas; shut the valve to starve it.", "is the size of a room now" }) then
      return "shut valve"
    end
    if l:find("draws one long arm back and back and back", 1, true) then return "whistle" end
  end
end
-- jam the generator when Hatchiyack charges, but not while Capsule 211 is still cooling from the last jam
function F.REACT.hatchiyack()
  local cooling = false
  return function(l)
    if matchAny(l, { "You pop Capsule 211", "You hold Capsule 211", "You thumb Capsule 211", "with a burst of antidote.",
                     "The capsule is still coughing up the last dose." }) then cooling = true end
    if l:find("Capsule 211 hums again", 1, true) then cooling = false end
    if not cooling and matchAny(l, { "A ring of ghost fire gathers around him", "a green glow gathers there, aimed at",
                                     "The glow in Hatchiyack's chest is blinding now" }) then return "jam generator" end
  end
end

-- your name, for "aimed at <name>": MSDP if it's there, else the name in "<name> hauls the main breaker down"
function F.myName()
  local M = rawget(_G, "MSDP")
  local n = M and type(M.Player) == "table" and M.Player.name
  if type(n) == "string" and n ~= "" then return n end
  return F.name
end

-- ---------------------------------------------------------------- travel
local TRAVEL = {
  westcapital = { area = "West Capital", first = { "recall", "press button", "s", "s", "enter vortex" }, ready = "You step through the portal." },
  otherworld = { area = "Otherworld Tournament Arena", ready = "You fly up high above the area!" },
}
local function travel(where)
  local t = TRAVEL[where]
  local cmds = t.first or {}
  if where == "otherworld" then cmds = {}; for c in F.otherworld:gmatch("[^;]+") do cmds[#cmds + 1] = c end end
  for _, c in ipairs(cmds) do send(c) end
  local function survey()
    send("survey")
    waitFor(t.area .. " in the survey", 15, function(l)
      local n, a = l:match("^%s*(%d+)%. (.-), go %a+")
      if a ~= t.area then return end
      send("survey " .. n .. " fly")
      waitFor("the flight to " .. t.area, 180, function(x)
        if x:find("You land on the ground in front of " .. t.area, 1, true) then
          send("enter")
          if where == "westcapital" then
            -- done on the prompt after the gate, once its own lines are in
            local at = false
            waitFor("West Capital Gate", 15, function(y)
              if y == "West Capital Gate" then at = true end
              if at and y:find("^%[Pl: ") then done(); return true end
            end)
          else done() end
          return true
        end
      end)
      return true
    end)
  end
  waitFor(where, where == "otherworld" and 15 or 60,
          function(l) if l:find(t.ready, 1, true) then survey(); return true end end,
          where == "otherworld" and survey or nil)
end

-- ---------------------------------------------------------------- specials
local SPECIAL = {}

-- Bulma's bench: wait, walk out and back in, until Capsule 211 is handed over.
-- F.line notices the hand-over whenever it shows (even mid-pursue, or while you do other quests).
local CAPSULE = "Bulma holds up a capsule with 211"
local function gotCapsule() F.capsule = nil; done() end
function SPECIAL.bench()
  if F.capsule then return gotCapsule() end
  run.tries = (run.tries or 0) + 1
  if run.tries > 6 then return fail("Bulma never handed over Capsule 211") end
  local secs = run.tries == 1 and 3 or F.benchWait
  if run.tries > 1 then info("white", "Bulma's bench: back in " .. secs .. "s (try " .. run.tries .. ")") end
  setTimer(secs, function()
    if F.capsule then return gotCapsule() end
    send("e"); send("w")
    run.mark = #run.lines + 1
    waitFor("Bulma", 20, function(l)
      if l:find(CAPSULE, 1, true) then gotCapsule(); return true end
      if l:find("Walk back in in about", 1, true) then SPECIAL.bench(); return true end
    end, SPECIAL.bench)
  end)
end

-- Back in the tower after a stop: `pursue raichi` climbs as far as the haze lets it, which is the
-- floor whose valve is still open. Walk to that valve room and carry on from its ghost.
local TOWER_RESUME = {
  ["Tower Stairwell, First Floor"]  = { "turles", { "e", "Gassed Offices", "n", "Upper Stairs, First Floor", "w", "Gassed Offices", "w", "Valve Room, First Floor" } },
  ["Upper Stairs, First Floor"]     = { "turles", { "w", "Gassed Offices", "w", "Valve Room, First Floor" } },
  ["Tower Stairwell, Second Floor"] = { "slug", { "s", "Records Stacks", "w", "Server Room", "w", "Valve Room, Second Floor" } },
  ["Upper Stairs, Second Floor"]    = { "slug", { "e", "Records Stacks", "e", "Tower Stairwell, Second Floor", "s", "Records Stacks", "w", "Server Room", "w", "Valve Room, Second Floor" } },
  ["Tower Stairwell, Third Floor"]  = { "cooler", { "e", "Executive Hall", "s", "Valve Room, Third Floor" } },
  ["Executive Hall"]                = { "cooler", { "s", "Valve Room, Third Floor" } },
  ["Upper Stairs, Third Floor"]     = { "cooler", { "w", "Executive Hall", "s", "Valve Room, Third Floor" } },
  ["Tower Stairwell, Fourth Floor"] = { "frieza", { "w", "Tank Farm", "s", "Valve Room, Fourth Floor" } },
  ["Tank Farm"]                     = { "frieza", { "s", "Valve Room, Fourth Floor" } },
  ["Upper Stairs, Fourth Floor"]    = { "frieza", { "e", "Tank Farm", "s", "Valve Room, Fourth Floor" } },
  ["Machine Floor Landing"]         = { "frieza", { "d", "Upper Stairs, Fourth Floor", "e", "Tank Farm", "s", "Valve Room, Fourth Floor" } },
  ["The Machine Floor"]             = { "hatchiyack", {} },
}
F.TOWER_RESUME = TOWER_RESUME
function SPECIAL.intower()
  run.walked = {}
  local r = TOWER_RESUME[here.room or ""]
  if not r then return nextStep() end   -- outside: the door first
  local at
  for i = run.i + 1, #run.steps do if run.steps[i].fight == r[1] then at = i; break end end
  local air = run.steps[at - 1]
  if air and air.special == "air" then at = at - 1 end
  local steps, wrapped = twalk(r[2]), false
  for i = at, #run.steps do
    local st = run.steps[i]
    -- the ghost may already be beaten (its valve still open): only fight it if it's there
    if st.fight and st.fight ~= "hatchiyack" and not wrapped then
      wrapped = true
      st = { fight = st.fight, dead = st.dead, timeout = st.timeout, react = st.react, spawn = "He stands between you and the valve" }
    end
    steps[#steps + 1] = st
  end
  info("white", "Already in the tower (" .. here.room .. "): on from " .. r[1])
  run.steps, run.i = steps, 0
  -- the way up so far, for a walk back down to the door
  for _, list in ipairs(TOWER) do
    for k = 1, #list, 2 do
      run.walked[#run.walked + 1] = { go = list[k], room = list[k + 1] }
      if list[k + 1] == here.room then return nextStep() end
    end
  end
  nextStep()
end

-- Capsule 211 at the tower door. No capsule (no answer we know): Dr. Briefs has a spare (`say capsule`, AutoQuest)
local THROWN, WARM = "You thumb the button and throw", "The capsule's button is still warm"
function SPECIAL.throw()
  run.mark = #run.lines + 1
  send("throw 211 n")
  local function spare()
    if run.spare then return fail("Still no Capsule 211 to throw") end
    run.spare = true
    info("white", "No Capsule 211: asking Dr. Briefs for a spare")
    run.handler = nil
    insert({ pursue("dr briefs"),
             cmd("say capsule", { "hands you a fresh Capsule 211.", "You have Capsule 211." }, { timeout = 20, bad = "The next capsule will be ready in" }),
             pursue("raichi", { ok = { "Your path is blocked", "You have successfully tracked down Dr. Raichi", "You're already in the same room!!" }, settle = 3 }),
             { special = "throw" } })
    nextStep()
  end
  waitFor("Capsule 211 thrown", 8, function(l)
    if l:find(THROWN, 1, true) or l:find(WARM, 1, true) then done(); return true end
    if l:find("It is meant for the tower's door.", 1, true) then fail("'throw 211 n' here: " .. l); return true end
    if matchAny(l, { "You don't have", "You do not have", "You aren't carrying", "Throw what?" }) then spare(); return true end
  end, spare)
end

-- the haze comes back 30 minutes after a throw: with too little clean air left, walk back down,
-- throw a new capsule at the door and climb back up to here
function SPECIAL.air(step)
  local left = (F.airUntil or 0) - clock()
  if left >= step.need then return nextStep() end
  info("white", "The capsule's clean air is running out: back down to the door for a new throw")
  local w, steps = run.walked or {}, {}
  for k = #w, 1, -1 do steps[#steps + 1] = { go = OPP[w[k].go], room = k > 1 and w[k - 1].room or "Tongari Tower Lobby" } end
  steps[#steps + 1] = { go = "s", room = "Tongari Square" }
  steps[#steps + 1] = { special = "throw" }
  steps[#steps + 1] = { go = "n", room = "Tongari Tower Lobby", already = true }
  for _, m in ipairs(w) do steps[#steps + 1] = { go = m.go, room = m.room } end
  insert(steps)
  nextStep()
end

-- the calls the drills give: "6 calls, 4 seconds each. First: point" then "Next: swing" ...
-- a missed call comes back as "Again: <call>"; "Three misses." ends the try (both from AutoQuest)
local function drillCall(l) return l:match("First: (.-)%s*$") or l:match("^Next: (.-)%s*$") or l:match("^Again: (.-)%s*$") end

function SPECIAL.drill(step)
  run.mark = #run.lines + 1   -- not the calls of a try that missed
  send("drill")
  waitFor("the drill", 120, function(l)
    local call = drillCall(l)
    if call then send(call); return false end
    if l:find(step.done, 1, true) then run.misses = nil; done(); return true end
    if l:find("Three misses.", 1, true) then
      run.misses = (run.misses or 0) + 1
      if run.misses > 3 then fail("Three misses at the drill, three times over"); return true end
      info("white", "Three misses: drilling again")
      run.handler = nil; setTimer(3, function() SPECIAL.drill(step) end)
      return true
    end
    if l:find("The dance will not take.", 1, true) then fail("The dance will not take (it needs 10 billion base PL)"); return true end
    if l:find("There is nothing here you can drill.", 1, true) or l == "Not here." then fail("No drill console in this room"); return true end
  end)
end

-- getting to King Kai: instant transmission, twice; then space (crecall, leave) and pursue
local IT_GONE = "You touch two fingers to your forehead and disappear suddenly."
local function kaiBySpace()
  info("white", "Instant transmission to King Kai failed twice: crecall, leave, pursue king kai")
  send("crecall"); send("leave")
  local function chase()
    run.mark = #run.lines + 1
    send("pursue king kai")
    waitFor("pursue king kai", 120, function(l)
      if l:find("You have successfully tracked down", 1, true) or l:find("You're already in the same room!!", 1, true) then done(); return true end
      if l:find("can't seem to sense", 1, true) or l == "You sense no ki." then fail("Can't find King Kai from space"); return true end
    end)
  end
  run.mark = #run.lines + 1
  waitFor("space", 10, function(l) if l:find("You can 'land' here.", 1, true) then chase(); return true end end, chase)
end
function SPECIAL.tokai()
  run.itTries = (run.itTries or 0) + 1
  if run.itTries > 2 then run.itTries = nil; return kaiBySpace() end
  run.mark = #run.lines + 1
  send("focus 'instant' king kai")
  local gone = false
  waitFor("instant transmission to King Kai", 15, function(l)
    if l:find(IT_GONE, 1, true) or l:find("But you are already in the same place as them.", 1, true) then gone = true end
    if gone and l:find("^%[Pl: ") then run.itTries = nil; done(); return true end
    if not gone and l:find("You failed.", 1, true) then setTimer(2, SPECIAL.tokai); run.handler = nil; return true end
  end, SPECIAL.tokai)
end

-- King Kai: the joke (laugh), walk out and back in, then "do it back to me in order".
-- Arriving by instant transmission he says nothing: walk out and back in for the joke.
-- His steps go one at a time, each after his answer to the last ("left!"); "Again: <call>" is sent
-- again, and after "Three misses." it's out and back in for a new list (AutoQuest)
function SPECIAL.kaikai()
  local joked, calls, at, tries = false, nil, 0, 0
  tempTimer(3, function()
    if run.active and not joked and here.room == "King Kai's Living Room" then send("s"); send("n") end
  end)
  local function nextCall()
    at = at + 1
    if calls[at] then send(calls[at]) end
  end
  waitFor("King Kai", 120, function(l)
    if l:find("Go on. Laugh.", 1, true) then joked = true; send("laugh"); return false end
    if l:find("Walk out and back in when you are ready", 1, true) then send("s"); send("n"); return false end
    local list = l:match("do it back to me in order, [^:]*: (.-)%. Go!")
    if list then
      calls, at = {}, 0
      for c in list:gmatch("[^,]+") do calls[#calls + 1] = c:match("^%s*(.-)%s*$") end
      nextCall()
      return false
    end
    if l:find("Fuuu... sion... HA!", 1, true) then done(); return true end
    if not calls then return false end
    local again = l:match("^Again: (.-)%s*$")
    if again then send(again); return false end
    if l:find("Three misses.", 1, true) then
      calls, tries = nil, tries + 1
      if tries > 3 then fail("Three misses with King Kai, three times over"); return true end
      info("white", "Three misses: out and back in for King Kai's steps again")
      send("s"); send("n")
      return false
    end
    local want = calls[at] and (calls[at]:gsub("^step ", "")) .. "!"
    if want and l:find(want, 1, true) then nextCall() end
  end)
end

-- The Core (AutoQuest's lines): smash the core when an android eyes it (and after 15 and 14 go down);
-- run from the red sphere when it's aimed at you, and come back once it lands, or after 21 seconds
local BACK_TO_CORE = { ["Core Antechamber"] = "s" }
F.BACK_TO_CORE = BACK_TO_CORE
function F.coreFight(s)
  local away, fled, lastFlee = false, nil, 0   -- away: true (fled), "back" (walking back)
  local function back()
    if run.steps[run.i] ~= s or away ~= true then return end
    if here.room == "The Core" then away = false; send(F.attack .. " " .. s.fight); return end
    local dir = BACK_TO_CORE[here.room or ""] or (fled and OPP[fled])
    if not dir then return fail("Ran from the red sphere to " .. tostring(here.room) .. " and can't find the way back to the core") end
    away = "back"; send(dir)
  end
  return function(l)
    if l:find("eyes slide to the glowing core on the floor", 1, true) or l:find("^Android 1[45] is dead!") then send("smash core") end
    local who = l:match("swells over his head, aimed at (%S+)%. Get out from under it")
    local me = F.myName()
    if who and (who:lower() == "you" or (me and who:lower() == me:lower())) then
      if not away then away = true; lastFlee = clock(); send("flee") end
      later(21, back)
    end
    if away == true and matchAny(l, { "S.S. Deadly Bomber! The red sphere crashes down on", "The red sphere hits an empty patch of floor" }) then
      later(1, back)
    end
    local dir = l:match("^You flee (%a+)")   -- guessed flee line: only used if the room isn't in BACK_TO_CORE
    if dir then fled = dir:sub(1, 1):lower() end
    if not away then return false end
    if l:find("^%[Pl: ") and here.room == "The Core" then
      if away == true and clock() - lastFlee >= 1 then lastFlee = clock(); send("flee") end   -- the flee didn't take
      if away == "back" then away = false; send(F.attack .. " " .. s.fight) end
    end
    return true
  end
end

-- ---------------------------------------------------------------- one step
local function runStep(s)
  -- a wait or special also sees what the step before it brought in (NPCs talk before "tracked down")
  if not (s.wait or s.special) then run.mark = #run.lines + 1 end
  run.arrived, run.atRoom = nil, nil
  if s.travel then
    if s.unless and here.area == s.unless then return nextStep() end
    return travel(s.travel)
  elseif s.go then
    if s.already and here.room == s.room then return nextStep() end
    send(s.go)
    waitFor(s.room, 20, function(l)
      -- jumped by a wandering enemy: hit back, and walk on once the fight is over
      local function hitBack() run.ambushed = "hit"; send(F.attack .. " " .. here.targetName:lower():match("(%S+)$")) end
      if l:find("You're fighting for your life!", 1, true) then
        run.ambushed = true
        if here.target and here.targetName then hitBack() end   -- else the next prompt names it
        setTimer(180, function() fail("Still fighting on the way to " .. s.room) end)
        return false
      end
      if run.ambushed == true and l:find("^%[Target: ") then hitBack(); return false end
      if run.ambushed and l:find("^%[Pl: ") and not here.combat then
        run.ambushed = nil; setTimer(20, function() fail("Timed out waiting for " .. s.room) end)
        send(s.go); return false
      end
      if l == "Alas, you cannot go that way..." then
        if s.already then nextStep() else fail("Can't go " .. s.go .. " towards " .. s.room) end
        return true
      end
      -- turned back (the lift without a key card): fight again, or wait, then the same move again
      local why = s.retry and matchAny(l, (function() local t = {}; for k in pairs(s.retry) do t[#t + 1] = k end; return t end)())
      if why then
        run.retries = (run.retries or 0) + 1
        if run.retries > 3 then fail("Can't go " .. s.go .. " towards " .. s.room .. ": " .. l); return true end
        local secs = s.retry[why]
        info("white", l .. (secs > 0 and (" Trying again in " .. secs .. "s") or ""))
        run.handler = nil
        insert({ s.retryFight, s })
        setTimer(math.max(secs, 1), nextStep)
        return true
      end
      if run.arrived then
        local a = run.arrived; run.arrived = nil
        if a ~= s.room then fail("Went " .. s.go .. " expecting " .. s.room .. " but got " .. a); return true end
        run.atRoom = true
      end
      if run.atRoom and l:find("^%[Pl: ") then
        run.atRoom = nil
        if s.tower and run.walked then run.walked[#run.walked + 1] = { go = s.go, room = s.room } end
        done(); return true
      end
    end)
  elseif s.cmd then
    send(s.cmd)
    waitFor("'" .. s.cmd .. "'", s.timeout or 15, function(l)
      if matchAny(l, s.ok) then done(); return true end
      if s.skip and matchAny(l, s.skip) then   -- already done: skip the rest of the stage
        info("white", "Already done (" .. l .. ")"); run.i = #run.steps; done(); return true
      end
      if s.bad and matchAny(l, s.bad) then fail("'" .. s.cmd .. "' here: " .. l); return true end
      if l:find(" is not here%.$") or l:find("^There is nothing here") then fail("'" .. s.cmd .. "' here: " .. l); return true end
    end)
  elseif s.pursue then
    send("pursue " .. s.pursue)
    local ok = s.ok or { "You have successfully tracked down", "You're already in the same room!!" }
    waitFor("pursue " .. s.pursue, 120, function(l)
      if matchAny(l, ok) then
        if s.settle then run.handler = nil; setTimer(s.settle, done) else done() end
        return true
      end
      if l:find("can't seem to sense", 1, true) or l == "You sense no ki." then
        fail("Can't find " .. s.pursue .. " from here"); return true
      end
    end)
  elseif s.fight then
    if s.spawn then
      local present = false
      for i = math.max(1, #run.lines - 40), #run.lines do if run.lines[i]:find(s.spawn, 1, true) then present = true end end
      if not present then return nextStep() end
    end
    send(F.attack .. " " .. s.fight)
    run.attacks = 1
    local react = s.react and F.REACT[s.react]()
    local core = s.core and F.coreFight(s)
    waitFor(type(s.dead) == "table" and s.dead[1] or s.dead, s.timeout, function(l)
      if matchAny(l, s.dead) then setTimer(2, done); run.handler = nil; return true end
      if react then local c = react(l); if c then send(c) end end
      if core and core(l) then return false end   -- away from the core (a bomb): no attacks for now
      if l == "They aren't here." or l:find(" is not here%.$") then done(); return true end
      -- a prompt with no target: the fight stopped (or the next one hasn't started) - hit again
      if l:find("^%[Pl: ") and not here.combat and run.attacks < 12 then
        run.attacks = run.attacks + 1
        send(F.attack .. " " .. s.fight)
      end
    end)
  elseif s.wait then
    waitFor(s.wait, s.timeout, function(l) if l:find(s.wait, 1, true) then done(); return true end end)
  elseif s.special then
    SPECIAL[s.special](s)
  elseif s.delay then
    setTimer(s.delay, nextStep)
  elseif s.send then   -- just send it (the loot), nothing to wait for
    send(s.send); setTimer(1, nextStep)
  end
end

nextStep = function()
  if not run.active then return end
  run.i = run.i + 1
  local s = run.steps[run.i]
  if not s then
    local i = INDEX[F.stage]
    local nxt = F.STAGES[i + 1]
    info("green", "Stage done: " .. F.stage .. (nxt and (" -> " .. nxt[1]) or ""))
    if not nxt then return F.stop(true) end
    F.stage = nxt[1]; save()
    return startStage()
  end
  -- never walk or act in the middle of a fight
  if here.combat and not s.fight then
    run.handler = function(l) if l:find("^%[Pl: ") and not here.combat then run.handler = nil; runStep(s); return true end end
    return
  end
  runStep(s)
end

startStage = function()
  local st = F.STAGES[INDEX[F.stage]]
  run.steps, run.i = {}, 0   -- a copy: steps get put in mid-stage
  for k, x in ipairs(st[3]) do run.steps[k] = x end
  if #run.steps == 0 then
    info("green", st[2])
    return F.stop(true)
  end
  info("white", "Stage " .. F.stage .. ": " .. st[2])
  nextStep()
end

function F.start()
  F.stop(true)
  run = { active = true, lines = {} }
  startStage()
end

-- the earpiece is lost (AutoQuest's lines): Goku's recording again (`watch recording`), then the stage again
local EARPIECE = { "You lost my earpiece?", "You will want Bulma's earpiece" }
local EAR_STAGES = { kaikai = true, gravity = true, hangar = true }
local function earpiece()
  if run.earpiece then return fail("Still no earpiece after watching the recording") end
  run.earpiece = "watching"
  info("white", "The earpiece is lost: watching Goku's recording again for it")
  run.handler = nil; stopTimer()
  run.steps = cat(pursue("dr briefs"), walk({ "e", "Capsule Corp West Gallery", "n", "Blueprint Archive" }),
    cmd("watch recording", { "The recording cuts out", "A small capsule earpiece is taped under the screen" }, { timeout = 20 }),
    F.STAGES[INDEX[F.stage]][3])
  run.i = 0
  setTimer(2, nextStep)   -- after the rest of what's on screen now
end

-- ---------------------------------------------------------------- every line
local WEST_CAPITAL = { ["West Capital Gate"] = true }
local SETTLE = { "It WORKS.", "Walk in on your own and I will settle up." }
function F.line(l)
  if type(l) ~= "string" then return end
  -- the room title is the line just before "Status:  ..."
  if l:find("^Status:  ") and here.prev then
    here.room = here.prev
    if WEST_CAPITAL[here.room] then here.area = "West Capital" end
    if here.room == "King Kai's Planet" then here.area = nil end
    if run.active then run.arrived = here.room end
  elseif l:find("^%[Time: ") then here.target = false
  elseif l:find("^%[Target: ") then here.target = true; here.targetName = l:match("^%[Target: ([^%]]+)%]")
  elseif l:find("^%[Pl: ") then here.combat = here.target end
  if l:find("You step through the portal.", 1, true) or l:find("You press the Zeno Button", 1, true) then here.area = nil end
  here.prev = l
  if F.stage == "bench" and l:find(CAPSULE, 1, true) then
    F.capsule = true
    if not run.active then
      F.capsule = nil; F.stage = "birds"; save()
      info("green", "Bulma handed over Capsule 211: stage birds next (`fus start`)")
    end
  end
  -- Capsule 211's clean air lasts 30 minutes (AutoQuest: 1800s, 1500s if the button is still warm)
  if l:find(THROWN, 1, true) then F.airUntil = clock() + 1800; save()
  elseif l:find(WARM, 1, true) and (F.airUntil or 0) < clock() + 1500 then F.airUntil = clock() + 1500; save() end
  F.name = l:match("^(%a+) hauls the main breaker down") or F.name
  -- fused into Bulma's workshop: split up, then walk in on your own
  if F.stage == "done" and matchAny(l, SETTLE) then
    F.stage = "settle"; save()
    info("green", "Bulma has seen the dance: split the fusion, then `fus start` to walk in on your own and settle up")
  end
  if not run.active then return end
  if EAR_STAGES[F.stage] and matchAny(l, EARPIECE) and run.earpiece ~= "watching" then return earpiece() end
  if run.earpiece == "watching" and matchAny(l, { "The recording cuts out", "A small capsule earpiece is taped under the screen" }) then
    run.earpiece = "watched"
  end
  local lines = run.lines
  lines[#lines + 1] = l
  if #lines > 400 then table.remove(lines, 1); run.mark = math.max(1, (run.mark or 1) - 1) end
  if run.handler and run.handler(l) then return end
end

-- ---------------------------------------------------------------- `fus` alias
F.HELP = {
  { "fus start",          "Carry on from the current stage (it's saved)" },
  { "fus status",         "The current stage" },
  { "fus stages",         "Every stage, in order" },
  { "fus stage <name>",   "Jump to a stage" },
  { "fus attack <cmd>",   "Attack used on quest enemies (now: " .. F.attack .. ")" },
  { "fus otherworld <c>", "Commands to get above King Kai's planet for the survey (now: " .. F.otherworld .. ")" },
  { "fus stop",           "Stop" },
  { "fus update",         "Update FusionQuest to the latest release" },
}
function F.help()
  cecho("\n<cyan>The West Capital fusion questline (fus):\n")
  for _, h in ipairs(F.HELP) do cecho(string.format("  <yellow>%-22s<white>%s\n", h[1], h[2])) end
end

function F.command(c, arg)
  if c == "start" or c == "go" then F.start()
  elseif c == "status" then info("white", "Stage " .. F.stage .. ": " .. F.STAGES[INDEX[F.stage]][2] .. (run.active and " (running)" or ""))
  elseif c == "stages" then
    for _, s in ipairs(F.STAGES) do cecho(string.format("  <%s>%-10s<white>%s\n", s[1] == F.stage and "green" or "yellow", s[1], s[2])) end
  elseif c == "stage" and arg then
    if not INDEX[arg] then return info("red", "No stage '" .. arg .. "': see `fus stages`") end
    F.stop(true); F.stage = arg; save(); info("white", "Stage set to " .. arg .. ": `fus start` to run it")
  elseif c == "attack" and arg then F.attack = arg; F.HELP[5][2] = "Attack used on quest enemies (now: " .. arg .. ")"; save(); info("white", "Attack: " .. arg)
  elseif c == "otherworld" and arg then F.otherworld = arg; save(); info("white", "Otherworld: " .. arg)
  elseif c == "stop" then F.stop()
  else F.help() end
end
