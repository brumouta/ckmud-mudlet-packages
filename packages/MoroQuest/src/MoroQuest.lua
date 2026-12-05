-- MoroQuest: helpers for the Moro questline (Agent Merus, Galactic Patrol). Type `moro help`.
-- 1. The prisoner manifest: the seal's key is a letter shift ("A reads as D": every letter moved
--    3 forward), so moving each letter back gives the five names to decipher.
-- 2. The wanted bulletins: post them at the spaceports of Earth, Vegeta, Namek, Iceria and Konats,
--    by recall, the Zeno Button and the Grand Atrium's vortexes (no ship).
-- With `moro auto` on (the default) the whole run chains by itself: say breakout to the Galactic
-- King, pursue Merus, decipher the names, walk back into his office to report, post the bulletins
-- and play the transmission.
-- 3. The recorded transmission: clan recall (`crecall`, Galactic Federation HQ), leave, fly to the Galactic Patrol Station and
--    walk to its Communications Deck, where Jaco's recording plays (landmark for the Prison Planet).
-- 4. The Power Core: fly to the Prison Planet, land, walk to the Power Core, read the plaque and
--    `reroute` the four breakers in the order its clues allow (worked out by trying every order).
-- 5. The riots: with the lights back on, a riot leader waits at the far end of cell blocks B, D
--    and C. Walk to each, kill it ("... goes down. 2 of 3 blocks quiet."), then head up towards
--    Warden Irico's office.
-- 6. The vault: past the Warden, through the archives to Moro's Vault, `get sealstone`, and take
--    it back to Merus (`pursue merus` reaches him from the vault).
-- 7. The vials: on Earth, Vegeta, Iceria and Konats, `calibrate` on the surface map gives the
--    distance to the grey patch ("Drain trace: 31 squares", counted along the grid), and close
--    up the way ("The needle swings south east"). Walk it down, kill the escapee that rises out
--    of it, `calibrate` again to bottle the light, then on to the next world.
moro = moro or {}
local M = moro

M.auto   = (M.auto == nil) and true or M.auto    -- chain every step by itself (off: show the next command only)
M.attack = M.attack or "de"                      -- used on rivals that jump you on the way
M.ki     = M.ki or nil                           -- a ki attack for Shimorekka (physical blows don't land); nil = M.attack
M.space  = M.space or "crecall"                  -- gets you somewhere you can `leave` into space (clan recall)
M.otherworld = M.otherworld or "recall;fly;fly"  -- King Kai's planet, then up above it for the Otherworld survey
M.names  = M.names or {}

local function info(color, msg) cecho("\n<" .. color .. ">[moro] " .. msg .. "\n") end
local function now() return type(getEpoch) == "function" and getEpoch() or os.time() end

-- The Kai Brand's progress survives restarts: the world the archivist named, and the brand in hand
local SAVE = (type(getMudletHomeDir) == "function" and getMudletHomeDir() or ".") .. "/MoroQuest.lua"
function M.save()
  if type(table.save) == "function" then pcall(table.save, SAVE, { brandWorld = M.brandWorld, brandHeld = M.brandHeld, ki = M.ki }) end
end
function M.load()
  local t = {}
  if type(table.load) == "function" and type(io) == "table" and io.exists and io.exists(SAVE) and pcall(table.load, SAVE, t) then
    M.brandWorld, M.brandHeld = t.brandWorld or M.brandWorld, t.brandHeld or M.brandHeld
    M.ki = t.ki or M.ki
  end
end

-- ---------------------------------------------------------------- 1. the prisoner manifest
-- Move every letter of word back by (to - from), keeping case
function M.decode(word, from, to)
  local shift = (to:upper():byte() - from:upper():byte()) % 26
  return (word:gsub("%a", function(c)
    local base = c:match("%u") and 65 or 97
    return string.char((c:byte() - base - shift) % 26 + base)
  end))
end

-- The whole manifest text (the game may wrap it over several lines)
function M.readManifest(text)
  text = text:gsub("%s+", " ")
  local from, to = text:match("key: (%a) reads as (%a)%.")
  local list = text:match("Priority names: (.-)%.%s*%d+ of %d+ deciphered")
  if not (from and list) then return end
  local done, total = text:match("(%d+) of (%d+) deciphered")
  M.names = {}
  for word in list:gmatch("[^,%s]+") do M.names[#M.names + 1] = M.decode(word, from, to) end
  info("green", "Key " .. from .. " = " .. to .. ": " .. table.concat(M.names, ", ")
    .. "  (" .. done .. " of " .. total .. " deciphered)")
  if M.auto or M.decipherNext then M.decipherNext = false; M.sendDecipher(); return M.names end
  if cechoLink then
    cecho("<white>  click to send: ")
    for i, n in ipairs(M.names) do
      cechoLink("<yellow>decipher " .. n, function() send("decipher " .. n) end, "send decipher " .. n, true)
      if i < #M.names then cecho("<white>, ") end
    end
    cecho("\n<grey>  or moro stage manifest to send them all\n")
  else
    cecho("<grey>  moro stage manifest sends decipher for each\n")
  end
  return M.names
end

function M.sendDecipher()
  for _, n in ipairs(M.names) do send("decipher " .. n) end
end
-- moro stage manifest: read the manifest in hand first, so names from an older run never go out
function M.decipher()
  M.decipherNext = true
  send("look prisonmanifest")
  tempTimer(10, function() M.decipherNext = false end)
end

-- ---------------------------------------------------------------- 2. the wanted bulletins
-- Each leg: from anywhere, recall to King Kai's Planet, the Zeno Button to the Grand Atrium,
-- walk to the planet's vortex, then on to its spaceport. Steps: a string is sent;
-- { pursue = "x" } tracks someone (again after a rival); { survey = "Area" } reads the area's
-- number from `survey`, flies there and waits to land; { wait = "text" } waits for a line.
M.PLANETS = { "Earth", "Vegeta", "Namek", "Iceria", "Konats" }
local TO_ATRIUM = { "recall", "press button" }
M.LEGS = {
  Earth  = { "s", "s", "enter vortex", { wait = "You step through the portal." },
             { pursue = "bartender" }, "w", "s" },
  Vegeta = { "s", "e", "e", "enter vortex", { wait = "You step through the portal." },
             { pursue = "pod master" } },
  Namek  = { "s", "w", "w", "enter vortex", { wait = "You step through the portal." },
             { survey = "Guru's Compound" }, "enter", { wait = "Guru's Compound - Entrance" },
             { pursue = "guide" } },
  Iceria = { "n", "w", "w", "enter vortex", { wait = "You step through the portal." },
             { survey = "City of Zero Nexus" }, "enter", { wait = "Zero Nexus - City Gates" },
             "n", "n", "n", "w" },
  Konats = { "n", "e", "e", "enter vortex", { wait = "You step through the portal." },
             { pursue = "porter" }, "s" },
}
M.POSTED = "You pin a bulletin"

local rep, repClear = {}   -- the walk back to Merus (defined further down)
local run = {}
local function clear()
  for _, id in ipairs(run.trigs or {}) do killTrigger(id) end
  if run.timer then killTimer(run.timer) end
  run.trigs, run.timer = {}, nil
end
function M.stop()
  repClear()
  local was = run.active
  clear(); run = {}
  if was then info("yellow", "Stopped") end
end
local function on(text, fn) run.trigs[#run.trigs + 1] = tempTrigger(text, fn) end
local function onRe(re, fn) run.trigs[#run.trigs + 1] = tempRegexTrigger(re, fn) end
local function timeout(secs, what)
  if run.timer then killTimer(run.timer) end
  run.timer = tempTimer(secs, function()
    run.timer = nil
    M.stop()
    info("yellow", "Timed out waiting for " .. what .. " - finish this part by hand, then moro stage <name> to carry on (moro stages lists them)")
  end)
end

-- "Still to post: Vegeta, Namek, Iceria and Konats." / "Still to post: none."
-- (what = "bottle" for Merus's "Still to bottle: Vegeta, Iceria and Konats.")
function M.parseLeft(text, what)
  local list = text:match("Still to " .. (what or "post") .. ": (.-)%.")
  if not list then return end
  local left = {}
  if list ~= "none" then
    for p in list:gsub(" and ", ", "):gmatch("[^,%s]+") do left[#left + 1] = p end
  end
  return left
end

local nextStep, nextLeg, doWalk
-- after `leave`: the space room says you can land; "You fly up into the air." only shows when you
-- weren't flying already
M.IN_SPACE = { "You can 'land' here.", "You fly up into the air." }

local function stepDone() clear(); run.i = run.i + 1; nextStep() end

local function doPursue(who)
  clear()
  send("pursue " .. who)
  on("You have successfully tracked down", stepDone)
  on("You're already in the same room!!", stepDone)
  timeout(90, "pursue " .. who)
end

local function doSurvey(area, arrive)
  arrive = arrive or ("You land on the ground in front of " .. area .. ".")
  clear()
  send("survey")
  onRe([[^\s*(\d+)\. (.+), go \w+]], function()
    if matches[3] ~= area then return end
    clear()
    send("survey " .. matches[2] .. " fly")
    on(arrive, stepDone)
    timeout(180, "the flight to " .. area)
  end)
  timeout(15, area .. " in the survey list")
end

-- { walk = { {dir, room}, ... }, from = "Start room" }: one move at a time, going by the room
-- names, so after a rival (or anything else) it carries on from wherever you are
doWalk = function(step)
  clear()
  local route = step.walk
  local function arrived(pos)
    run.walkPos = pos
    if pos >= #route then run.walkPos = nil; return stepDone() end
    send(route[pos + 1][1])
  end
  onRe([[^.*$]], function()
    local l = line or ""
    -- (not twice: this trigger also sees the line that started the walk)
    if l == step.from then
      if run.walkPos ~= 0 then arrived(0) end
      return
    end
    for i, r in ipairs(route) do
      if l == r[2] then
        if run.walkPos ~= i then arrived(i) end
        return
      end
    end
  end)
  timeout(step.timeout or 120, "the walk to " .. route[#route][2])
  if run.walkPos then send("look") else arrived(0) end
end

nextStep = function()
  local leg = run.leg
  if not leg then return end
  local step = leg[run.i]
  if step == nil and run.finish then return run.finish() end
  if step == nil then   -- at the spaceport
    clear()
    send("post bulletin")
    local function posted(left)
      clear()
      M.left = left
      run.leg = nil
      if #left == 0 then
        run.active = false
        info("green", "All five bulletins posted. Off to the Station's comms deck for the recorded transmission.")
        run.timer = tempTimer(2, function() run.timer = nil; M.comms() end)
        return
      end
      if run.only then run.active = false; return info("green", "Posted. Still to post: " .. table.concat(left, ", ")) end
      nextLeg()
    end
    -- "You pin a bulletin ... Still to post: Namek, Iceria and Konats." (may wrap onto more lines)
    local text
    on(M.POSTED, function()
      text = line or ""
      local left = M.parseLeft(text)
      if left then return posted(left) end
      local more = 0
      onRe([[^.*$]], function()
        more = more + 1
        text = text .. " " .. (line or "")
        local l2 = M.parseLeft(text)
        if l2 then return posted(l2) end
        if more >= 3 then posted({}) end
      end)
    end)
    timeout(15, "the bulletin on " .. run.planet)
    return
  end
  if type(step) == "string" then send(step); run.i = run.i + 1; return nextStep() end
  if step.pursue then return doPursue(step.pursue) end
  if step.walk then return doWalk(step) end
  if step.leader then
    clear()
    if (M.quiet or 0) >= step.leader then return stepDone() end
    return timeout(30, "the riot leader in block " .. step.block
      .. " (look around the block's far end; once it's dead, moro stage riots carries on)")
  end
  if step.survey then return doSurvey(step.survey, step.arrive) end
  if step.hunt then return M.hunt() end
  if step.signal then return M.signal() end
  if step.brandFollow then return M.brandFollow(step.brandFollow) end
  if step.brandCord then return M.brandCord() end
  if step.call then step.call(); run.i = run.i + 1; return nextStep() end
  if step.cmds then   -- a ;-list, through aliases when Mudlet has them (e.g. your own `ot`)
    for raw in step.cmds:gmatch("[^;]+") do
      local c = raw:match("^%s*(.-)%s*$")
      if type(expandAlias) == "function" then expandAlias(c) else send(c) end
    end
    run.i = run.i + 1; return nextStep()
  end
  if step.delay then clear(); run.timer = tempTimer(step.delay, function() run.timer = nil; stepDone() end); return end
  if step.wait then
    clear()
    local waits = type(step.wait) == "table" and step.wait or { step.wait }
    for _, w in ipairs(waits) do on(w, stepDone) end
    if step.soft then   -- nothing came: carry on anyway
      run.timer = tempTimer(step.timeout or 30, function() run.timer = nil; if run.active then stepDone() end end)
      return
    end
    return timeout(step.timeout or 30, waits[1])
  end
end

local function startLeg(planet)
  run.planet, run.leg, run.i = planet, {}, 1
  for _, s in ipairs(TO_ATRIUM) do run.leg[#run.leg + 1] = s end
  for _, s in ipairs(M.LEGS[planet]) do run.leg[#run.leg + 1] = s end
  info("green", "Bulletins: off to " .. planet)
  nextStep()
end

nextLeg = function()
  local left = M.left
  for _, p in ipairs(M.PLANETS) do
    local want = not left
    for _, l in ipairs(left or {}) do if l == p then want = true end end
    if want and not run.tried[p] then run.tried[p] = true; return startLeg(p) end
  end
  run.active = false
  info("yellow", "Bulletins: nothing left to post that I know of"
    .. ((left and #left > 0) and (" (still: " .. table.concat(left, ", ") .. ")") or ""))
end

-- moro bulletins [planet]: post at every spaceport still to do, or just one
function M.bulletins(planet)
  M.stop()
  run = { active = true, tried = {}, trigs = {} }
  if planet then
    for _, p in ipairs(M.PLANETS) do
      if p:lower() == planet:lower() then run.only = true; return startLeg(p) end
    end
    run.active = false
    return info("yellow", "Planets: " .. table.concat(M.PLANETS, ", "))
  end
  nextLeg()
end

-- ---------------------------------------------------------------- 3. the recorded transmission
-- M.space (crecall: the Galactic Federation clan hall) then `leave` into space; fly to the Patrol Station
-- (from `survey`), enter its hangar and walk n, n, w to the Communications Deck, where it plays.
M.COMMS = { "leave",
  { survey = "Galactic Patrol Station", arrive = "You have arrived at Galactic Patrol Station." },
  "enter", { wait = "Patrol Station Hangar" }, "n", "n", "w",
  { wait = "The recording ends with coordinates", timeout = 60 } }

function M.comms()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the comms deck", i = 1, leg = { M.space } }
  for _, s in ipairs(M.COMMS) do run.leg[#run.leg + 1] = s end
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "Transmission played: next is the Prison Planet"
      .. (M.landmark and (", landmark " .. M.landmark .. " on the Space Map survey") or ""))
    if M.auto then run.timer = tempTimer(2, function() run.timer = nil; M.prison() end) end
  end
  info("green", "Off to the Station's comms deck")
  nextStep()
end

-- ---------------------------------------------------------------- 4. the Power Core
-- M.space, leave, fly to the Prison Planet, `land` on its Landing Pad, then walk to the Power Core
-- (the route the landing pad's notice gives) and read the plaque.
M.TO_CORE = {
  { "n", "Shielded Approach" }, { "n", "Customs Apron" }, { "n", "Outer Yard" }, { "n", "Gatehouse" },
  { "n", "Escort Gate" }, { "n", "Arrival Cage" }, { "n", "Prisoner Ramp" }, { "n", "Admission Stair" },
  { "e", "Workshop Stair" }, { "d", "Workers' Muster" }, { "w", "Tool Issue Cage" },
  { "w", "Maintenance Office" }, { "w", "Pump Repair Bay" }, { "d", "Power Stair" },
  { "n", "Power Control Vestibule" }, { "n", "Power Core" },
}
M.PRISON = { "leave",
  { survey = "Prison Planet", arrive = "You have arrived at Prison Planet." },
  "land", { wait = "Landing Pad" },
  { walk = M.TO_CORE, from = "Landing Pad" },
  "look plaque" }

-- moro prison: from anywhere; moro core: already on the Prison Planet's Landing Pad (or on the way)
function M.prison(fromPad)
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the Power Core", i = 1, leg = {} }
  if fromPad then
    run.leg[1] = { walk = M.TO_CORE, from = "Landing Pad" }
    run.walkPos = -1   -- position unknown: `look` first
    run.leg[2] = "look plaque"
  else
    run.leg[1] = M.space
    for _, s in ipairs(M.PRISON) do run.leg[#run.leg + 1] = s end
  end
  run.finish = function() clear(); run.active = false; run.leg = nil end
  info("green", "Off to the Prison Planet's Power Core")
  nextStep()
end

-- The plaque: "Breaker order for today: Green is never last. Green goes last unless red goes
-- first. Gold sits beside red." Each clue becomes a test on an order; every order of the
-- breakers is tried and the one that passes them all is sent as `reroute <color>` four times.
local ORD = { first = 1, second = 2, third = 3, fourth = 4, fifth = 5 }
local function place(word, n) if word == "last" then return n end return ORD[word] end

-- Returns a test function(pos, n) for one clue, or nil if the clue isn't understood.
-- isColor[word] says which words are breakers; a clue naming anything else isn't understood.
local COUNT = { no = 0, none = 0, zero = 0, one = 1, a = 1, two = 2, three = 3 }
function M.clue(s, isColor)
  s = (" " .. s:lower() .. " "):gsub("[,;:!]", " "):gsub("n't ", " not ")
    :gsub(" 1st ", " first "):gsub(" 2nd ", " second "):gsub(" 3rd ", " third "):gsub(" 4th ", " fourth ")
    :gsub("%s+", " ")
  -- "one breaker sits between gold and red", "there are two breakers between ...", "no breaker between"
  local cnt, a, b = s:match(" (%a+) breakers? [%a ]-between (%a+) and (%a+) ")
  if cnt and COUNT[cnt] and isColor[a] and isColor[b] then
    local gap = COUNT[cnt] + 1
    return function(pos) return math.abs(pos[a] - pos[b]) == gap end
  end
  -- drop "the", "breaker(s)", "always", "exactly", "somewhere", "either" and the verbs
  s = s:gsub(" the ", " "):gsub(" breakers? ", " "):gsub(" always ", " "):gsub(" exactly ", " ")
       :gsub(" somewhere ", " "):gsub(" either ", " ")
  for _ = 1, 2 do
    s = s:gsub(" is ", " "):gsub(" are ", " "):gsub(" goes ", " "):gsub(" go ", " ")
         :gsub(" comes ", " "):gsub(" come ", " "):gsub(" sits ", " "):gsub(" sit ", " ")
         :gsub(" stands ", " "):gsub(" stand ", " "):gsub(" placed ", " "):gsub(" does ", " ")
         :gsub(" do ", " "):gsub(" in ", " "):gsub(" at ", " "):gsub(" position ", " ")
         :gsub(" place ", " "):gsub(" spot ", " "):gsub(" slot ", " ")
  end
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  s = " " .. s .. " "
  local neg = s:find(" never ") or s:find(" not ")
  s = s:gsub(" never ", " "):gsub(" not ", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  local function col(...) for _, w in ipairs({ ... }) do if not isColor[w] then return false end end return true end
  local function at(w) return w == "last" or ORD[w] end
  local function want(r) if neg then return not r end return r end
  local p, q, x, y
  -- "<a> last unless <b> first"
  a, p, b, q = s:match("^(%a+) (%a+) unless (%a+) (%a+)$")
  if a and col(a, b) and at(p) and at(q) then
    return function(pos, n) return pos[a] == place(p, n) or pos[b] == place(q, n) end
  end
  -- "<a> first if <b> last"
  a, p, b, q = s:match("^(%a+) (%a+) if (%a+) (%a+)$")
  if a and col(a, b) and at(p) and at(q) then
    return function(pos, n) return pos[b] ~= place(q, n) or pos[a] == place(p, n) end
  end
  -- "<a> neither first nor last"
  a, p, q = s:match("^(%a+) neither (%a+) nor (%a+)$")
  if a and col(a) and at(p) and at(q) then
    return function(pos, n) return pos[a] ~= place(p, n) and pos[a] ~= place(q, n) end
  end
  -- "<a> first or last", "<a> one end / either end / an end"
  a, p, q = s:match("^(%a+) (%a+) or (%a+)$")
  if a and col(a) and at(p) and at(q) then
    return function(pos, n) return want(pos[a] == place(p, n) or pos[a] == place(q, n)) end
  end
  a = s:match("^(%a+) %a+ ends?$") or s:match("^(%a+) ends?$")
  if a and col(a) then return function(pos, n) return want(pos[a] == 1 or pos[a] == n) end end
  -- "<a> last", "<a> never first"
  a, p = s:match("^(%a+) (%a+)$")
  if a and col(a) and at(p) then return function(pos, n) return want(pos[a] == place(p, n)) end end
  -- "<a> and <b> side by side / next to each other / adjacent / together"
  a, b = s:match("^(%a+) and (%a+) side by side$")
  if not a then a, b = s:match("^(%a+) and (%a+) next to each other$") end
  if not a then a, b = s:match("^(%a+) and (%a+) adjacent$") end
  if not a then a, b = s:match("^(%a+) and (%a+) together$") end
  if a and col(a, b) then return function(pos) return want(math.abs(pos[a] - pos[b]) == 1) end end
  -- "<a> beside <b>", "<a> next to <b>", "<a> adjacent to <b>"
  a, b = s:match("^(%a+) beside (%a+)$")
  if not a then a, b = s:match("^(%a+) next to (%a+)$") end
  if not a then a, b = s:match("^(%a+) adjacent to (%a+)$") end
  if a and col(a, b) then return function(pos) return want(math.abs(pos[a] - pos[b]) == 1) end end
  -- "<a> right / directly / immediately / just after <b>" (and before)
  a, x, b = s:match("^(%a+) %a+ (%a+) (%a+)$")
  if a and col(a, b) and (x == "after" or x == "before") then
    local w = s:match("^%a+ (%a+) ")
    if w == "right" or w == "directly" or w == "immediately" or w == "just" then
      local d = (x == "after") and 1 or -1
      return function(pos) return want(pos[a] == pos[b] + d) end
    end
  end
  -- "<a> before <b>", "<a> after <b>", "<a> earlier/later than <b>"
  a, x, b = s:match("^(%a+) (%a+) (%a+)$")
  if not a then a, x, b = s:match("^(%a+) (%a+) than (%a+)$") end
  if a and col(a, b) then
    if x == "before" or x == "earlier" or x == "ahead" then return function(pos) return want(pos[a] < pos[b]) end end
    if x == "after" or x == "later" or x == "behind" then return function(pos) return want(pos[a] > pos[b]) end end
  end
end

local unpack = table.unpack or unpack   -- Mudlet's Lua is 5.1
local function permutations(list)
  local out = {}
  local function go(prefix, rest)
    if #rest == 0 then out[#out + 1] = prefix; return end
    for i = 1, #rest do
      local p, r = { unpack(prefix) }, { unpack(rest) }
      p[#p + 1] = table.remove(r, i)
      go(p, r)
    end
  end
  go({}, list)
  return out
end

-- text: everything after "Breaker order for today:"; colors: the breakers in the room
-- Returns the orders that fit and the clues that weren't understood
function M.solve(text, colors)
  local tests, unknown, isColor = {}, {}, {}
  for _, c in ipairs(colors) do isColor[c] = true end
  for sentence in text:gmatch("[^%.]+") do
    if sentence:find("%a") then
      local f = M.clue(sentence, isColor)
      if f then tests[#tests + 1] = f else unknown[#unknown + 1] = (sentence:gsub("^%s+", "")) end
    end
  end
  local fits = {}
  for _, order in ipairs(permutations(colors)) do
    local pos = {}
    for i, c in ipairs(order) do pos[c] = i end
    local good = true
    for _, f in ipairs(tests) do
      local okc, res = pcall(f, pos, #order)
      if not okc or not res then good = false; break end
    end
    if good then fits[#fits + 1] = order end
  end
  return fits, unknown
end

M.breakers = M.breakers or {}
function M.plaque(text)
  local colors = M.breakers
  if #colors < 2 then colors = { "gold", "green", "blue", "red" } end
  local fits, unknown = M.solve(text, colors)
  if #unknown > 0 then info("yellow", "Clues I don't know yet: " .. table.concat(unknown, "; ")) end
  if #fits == 1 then
    local order = fits[1]
    info("green", "Breaker order: " .. table.concat(order, ", "))
    if M.auto then
      for _, c in ipairs(order) do send("reroute " .. c) end
    else
      cecho("<grey>  send: reroute " .. table.concat(order, ", reroute ") .. "\n")
    end
    return order
  end
  if #fits == 0 then
    info("red", "No order fits those clues - work it out by hand: reroute <color> for each")
  else
    local opts = {}
    for _, o in ipairs(fits) do opts[#opts + 1] = table.concat(o, " ") end
    info("yellow", "More than one order fits: " .. table.concat(opts, " | ") .. " - pick one by hand")
  end
end

-- ---------------------------------------------------------------- 5. the riots
-- From the Power Core back up to the Central Guard Post (under Arrival Records), then the far end
-- of each block: B (west, the Exercise Pen), D (below, west, the Nest), C (east, the Chapel).
-- The leader steps out as you walk in; after the last one, up to the Administrative Stair.
M.RIOT_LEGS = {
  { walk = {
      { "s", "Power Control Vestibule" }, { "s", "Power Stair" }, { "u", "Pump Repair Bay" },
      { "e", "Maintenance Office" }, { "e", "Tool Issue Cage" }, { "e", "Workers' Muster" },
      { "u", "Workshop Stair" }, { "w", "Admission Stair" }, { "u", "Admission Hall" },
      { "n", "Duty Clerk's Counter" }, { "n", "Arrival Records" }, { "d", "Central Guard Post" },
      { "w", "Cell Block B, Entrance" }, { "w", "Cell Block B, Guard Walk" },
      { "w", "Cell Block B, Lower Gallery" }, { "w", "Cell Block B, Reinforced Doors" },
      { "w", "Cell Block B, Far Gate" }, { "w", "Cell Block B, Exercise Pen" } },
    from = "Power Core" },
  { leader = 1, block = "B" },
  { walk = {
      { "e", "Cell Block B, Far Gate" }, { "e", "Cell Block B, Reinforced Doors" },
      { "e", "Cell Block B, Lower Gallery" }, { "e", "Cell Block B, Guard Walk" },
      { "e", "Cell Block B, Entrance" }, { "e", "Central Guard Post" }, { "d", "Cell Wing Stair" },
      { "n", "Cell Block Junction" }, { "w", "Cell Block D, Entrance" }, { "w", "Cell Block D, Guard Walk" },
      { "w", "Cell Block D, Isolation Gallery" }, { "w", "Cell Block D, Sealed Doors" },
      { "s", "Cell Block D, Nest" } },
    from = "Cell Block B, Exercise Pen" },
  { leader = 2, block = "D" },
  { walk = {
      { "n", "Cell Block D, Sealed Doors" }, { "e", "Cell Block D, Isolation Gallery" },
      { "e", "Cell Block D, Guard Walk" }, { "e", "Cell Block D, Entrance" }, { "e", "Cell Block Junction" },
      { "e", "Cell Block C, Entrance" }, { "e", "Cell Block C, Guard Walk" }, { "e", "Cell Block C, Upper Gallery" },
      { "e", "Cell Block C, Narrow Doors" }, { "e", "Cell Block C, Far Gate" }, { "e", "Cell Block C, Chapel" } },
    from = "Cell Block D, Nest" },
  { leader = 3, block = "C" },
  { walk = {
      { "w", "Cell Block C, Far Gate" }, { "w", "Cell Block C, Narrow Doors" }, { "w", "Cell Block C, Upper Gallery" },
      { "w", "Cell Block C, Guard Walk" }, { "w", "Cell Block C, Entrance" }, { "w", "Cell Block Junction" },
      { "s", "Cell Wing Stair" }, { "u", "Central Guard Post" }, { "u", "Arrival Records" },
      { "s", "Duty Clerk's Counter" }, { "u", "Administrative Stair" } },
    from = "Cell Block C, Chapel" },
}

-- moro riots: from the Power Core (or anywhere along the way, after a stop)
function M.riots()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the riots", i = 1, leg = {} }
  for _, s in ipairs(M.RIOT_LEGS) do run.leg[#run.leg + 1] = s end
  -- carry on from the first block that isn't quiet yet
  local q = M.quiet or 0
  if q > 0 then
    run.i = 2 * q + 1
    run.walkPos = -1   -- position unknown: `look` first
  end
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "Cell blocks quiet: on to Warden Irico and the vault")
    if M.auto then run.timer = tempTimer(1, function() run.timer = nil; M.vault() end) end
  end
  info("green", "Riots: off to the leaders in blocks B, D and C")
  nextStep()
end

-- ---------------------------------------------------------------- 6. the vault and the sealstone
M.VAULT_LEGS = {
  { walk = { { "n", "Officers' Landing" }, { "n", "Duty Office" }, { "n", "Warden's Antechamber" },
             { "n", "Warden's Office" } },
    from = "Administrative Stair" },
  { walk = { { "e", "Records Passage" }, { "e", "Admission Archive" }, { "n", "Sentence Archive" },
             { "n", "Inspection Records" }, { "w", "Evidence Office" }, { "w", "Evidence Lockup" },
             { "d", "Vault Corridor" }, { "d", "Moro's Vault" } },
    from = "Warden's Office" },
  "get sealstone", { wait = "You lift the sealstone", timeout = 15 },
}

-- moro vault: from the Administrative Stair (or anywhere along the way to the vault)
function M.vault()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the vault", i = 1, leg = {} }
  for _, s in ipairs(M.VAULT_LEGS) do run.leg[#run.leg + 1] = s end
  run.walkPos = -1   -- `look` first to see where on the way you are
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "Got the sealstone: taking it to Merus")
    if M.auto then run.timer = tempTimer(1, function() run.timer = nil; M.merus() end) end
  end
  info("green", "Off to Warden Irico and Moro's Vault")
  nextStep()
end

-- moro merus: `pursue merus` reaches his office from the vault (no flying needed); he takes the
-- sealstone as you walk in ("A Kai seal, ten million years old...") and pays you
function M.merus()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "Merus", i = 1, leg = { { pursue = "merus" } } }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "With Merus and the sealstone")
    M.nudgeMerus()
  end
  info("green", "Off to Merus with the sealstone")
  nextStep()
end

-- ---------------------------------------------------------------- 7. the vials
M.VIAL_PLANETS = { "Earth", "Vegeta", "Iceria", "Konats" }
local OPP  = { n = "s", s = "n", e = "w", w = "e" }
local PERP = { n = "e", s = "e", e = "n", w = "n" }   -- the other axis
local TURN = { e = "s", s = "w", w = "n", n = "e" }   -- blocked: try the next way round

-- "south east" -> { "s", "e" }
function M.needle(s)
  local d = {}
  s = (s or ""):lower()
  if s:find("north") then d[#d + 1] = "n" elseif s:find("south") then d[#d + 1] = "s" end
  if s:find("east") then d[#d + 1] = "e" elseif s:find("west") then d[#d + 1] = "w" end
  return d
end

local nextVial
local function bottled(n, total)
  clear()
  local h = run.hunt or {}
  run.hunt, run.resume = nil, nil
  if M.vialsLeft then
    for i, p in ipairs(M.vialsLeft) do if p == run.planet then table.remove(M.vialsLeft, i); break end end
  end
  if n >= total then
    M.vialsLeft = {}
    -- pursue can't sense Merus from a planet: out into space first
    run.leg = { M.space, "leave", { wait = M.IN_SPACE }, { pursue = "merus" } }
    run.i = 1; run.planet = "Merus"
    run.finish = function()
      clear(); run.active = false; run.leg = nil
      info("green", "All vials bottled: with Merus")
      M.nudgeMerus()
    end
    info("green", "Vial " .. n .. " of " .. total .. ": all bottled, back to Merus")
    return nextStep()
  end
  info("green", "Vial " .. n .. " of " .. total .. " bottled on " .. (run.planet or "this world") .. " (" .. (h.steps or 0) .. " readings)")
  if run.only then run.active = false; return end
  run.timer = tempTimer(2, function() run.timer = nil; if run.active then nextVial() end end)
end

-- Walk the drain trace down: the distance is counted along the grid, so go one way until it
-- stops dropping, step back, then the other way; the needle, once it shows, says which way.
function M.hunt()
  clear()
  local h = run.hunt
  if not h then h = { dir = "e", steps = 0, n = 0 }; run.hunt = h end
  h.fresh = true
  run.resume = M.hunt
  h.pending = nil
  local function go(...)
    for _, d in ipairs({ ... }) do send(d) end
    send("calibrate")
  end
  -- The trace is counted along the grid, so while it drops one a step we can walk several squares
  -- per reading: half the distance, or all of it once the other axis is lined up.
  local function batch(d)
    local n = h.aligned and d or math.floor(d / 2)
    n = math.max(1, math.min(n, 20))
    h.pending = { n = n, dir = h.dir, before = d }
    local moves = {}
    for i = 1, n do moves[i] = h.dir end
    go((table.unpack or unpack)(moves))
  end
  -- a blocked or refused move spoils the sums: the next reading starts over from where we are
  on("Alas, you cannot go that way", function() if h.pending then h.pending.blocked = true end end)
  on("You're fighting for your life", function() if h.pending then h.pending.blocked = true end end)
  on("Drain trace: ", function()
    local l = line or ""
    timeout(60, "the drain trace")
    h.steps = h.steps + 1
    if h.steps > 600 then M.stop(); return info("yellow", "Lost the drain trace: find the grey patch by hand") end
    if l:find("Drain trace: zero") then
      h.pending = nil
      local who = l:match("([^%.!]-) rises out of the grey patch")
      who = who and who:match("^%s*(.-)%s*$")
      if who and who ~= "" then
        info("yellow", "The escapee: " .. who .. " - fighting")
        send(M.attack .. " " .. (who:match("^(%S+)") or who):lower())
        timeout(300, "the fight with " .. who .. " to end")
      else
        send("calibrate")   -- already beaten here: bottle it
      end
      return
    end
    local d = tonumber(l:match("Drain trace: (%d+) square"))
    if not d then return end
    local dirs = M.needle(l:match("The needle swings ([%a ]-)%."))
    if #dirs > 0 then
      h.pending = nil
      h.n = h.n + 1
      h.dir, h.gained, h.reversed, h.prev, h.fresh = dirs[(h.n % #dirs) + 1], true, false, d, false
      return go(h.dir)
    end
    local p = h.pending
    h.pending = nil
    if p and not p.blocked and p.before - d ~= p.n then
      -- went past the patch's line on this axis: a steps before it, n - a after (drop = 2a - n)
      local a2 = p.n + (p.before - d)
      if a2 >= 0 and a2 < 2 * p.n and a2 % 2 == 0 then
        local back = p.n - a2 / 2
        local rest = d - back
        local moves = {}
        for i = 1, back do moves[i] = OPP[p.dir] end
        h.dir, h.gained, h.reversed, h.prev, h.aligned = PERP[p.dir], false, false, rest, true
        if rest > 0 then moves[#moves + 1] = h.dir end   -- lined up: try the other axis
        return go((table.unpack or unpack)(moves))
      end
    end
    if p and (p.blocked or p.before - d ~= p.n) then   -- the sums don't add up: one step at a time again
      h.gained, h.reversed, h.aligned, h.prev = false, false, false, d
      return go(h.dir)
    end
    if h.fresh or not h.prev then h.fresh, h.prev = false, d; return go(h.dir) end
    if d < h.prev then h.gained, h.prev = true, d; return batch(d) end
    if d > h.prev then
      if h.gained or h.reversed then   -- went past it on this axis (or worse both ways): back, other axis
        local back = OPP[h.dir]
        h.dir, h.gained, h.reversed = PERP[h.dir], false, false
        return go(back, h.dir)
      end
      h.reversed, h.dir = true, OPP[h.dir]   -- wrong way: turn round
      return go(h.dir, h.dir)
    end
    h.blocked = (h.blocked or 0) + 1        -- the same: that way's blocked
    if h.blocked > 8 then M.stop(); return info("yellow", "Stuck on the map: walk round it, then moro stage hunt") end
    h.dir, h.gained, h.reversed, h.prev = TURN[h.dir], false, false, d
    go(h.dir)
  end)
  on("The spectrometer finds no drain trace here", function()
    M.stop()
    info("yellow", "No drain trace here: calibrate out on the planet's surface map, not in a city (then moro stage hunt)")
  end)
  on("The escapee collapses into grey dust", function() send("calibrate") end)
  -- Hollow Vess fades out of the fight: calibrate again brings it back (AutoQuest does the same)
  on("Vess fades", function() send("calibrate") end)
  on("Vess slips out of sight", function() send("calibrate") end)
  on(" is still feeding here.", function()
    local who = (line or ""):match("([%a' ]-) is still feeding here")
    who = who and who:match("^%s*(.-)%s*$")
    if who and who ~= "" then send(M.attack .. " " .. (who:match("(%S+)$") or who):lower()) end
  end)
  onRe([[^You bottle what is left of the light\. (\d+) of (\d+) vials]], function()
    bottled(tonumber(matches[2]), tonumber(matches[3]))
  end)
  on("All four vials are full", function() bottled(4, 4) end)
  timeout(60, "the drain trace")
  info("green", "Hunting the grey patch" .. (run.planet and (" on " .. run.planet) or ""))
  send("calibrate")
end

local function startVial(planet)
  run.planet, run.leg, run.i, run.hunt, run.finish = planet, {}, 1, nil, nil
  for _, s in ipairs(TO_ATRIUM) do run.leg[#run.leg + 1] = s end
  for _, s in ipairs(M.LEGS[planet]) do
    run.leg[#run.leg + 1] = s
    if type(s) == "table" and s.wait == "You step through the portal." then break end
  end
  run.leg[#run.leg + 1] = { hunt = true }
  info("green", "Vials: off to " .. planet)
  nextStep()
end

nextVial = function()
  local left = M.vialsLeft
  for _, p in ipairs(M.VIAL_PLANETS) do
    local want = not left
    for _, l in ipairs(left or {}) do if l == p then want = true end end
    if want and not run.tried[p] then run.tried[p] = true; return startVial(p) end
  end
  run.active = false
  info("yellow", "Vials: nothing left that I know of (Merus says which worlds are left)")
end

-- moro vials [planet]: through the Zeno Button vortexes to each world still to bottle
function M.vials(planet)
  M.stop()
  run = { active = true, tried = {}, trigs = {} }
  if planet then
    for _, p in ipairs(M.VIAL_PLANETS) do
      if p:lower() == planet:lower() then run.only = true; return startVial(p) end
    end
    run.active = false
    return info("yellow", "Vials are on " .. table.concat(M.VIAL_PLANETS, ", "))
  end
  nextVial()
end

-- moro hunt: already on the surface map, find the grey patch from here
function M.huntHere()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, only = true }
  M.hunt()
end

-- ---------------------------------------------------------------- 8. the waybill
-- On the Macareni freighter (Brigade Anchorage): read the stolen waybill, walk the holds north
-- from the Docking Collar reading each crate, and find the line that doesn't match.
M.HOLDS = {
  { "n", "Forward Cargo Checkpoint" }, { "n", "Ration Freight Bay" }, { "n", "Garment Freight Bay" },
  { "n", "Insulated Cargo Bay" }, { "n", "Machinery Freight Bay" }, { "n", "Ore Freight Bay" },
  { "n", "Medical Freight Bay" }, { "n", "Secured Energy Freight Bay" },
}
M.bill, M.hold = M.bill or {}, M.hold or {}

-- the waybill lines that don't match their crate: { {line, crate, why}, ... }
function M.mismatches()
  local out = {}
  for i, b in ipairs(M.bill) do
    local h = M.hold[b.crate]
    local why
    if not h then why = "not seen in the holds"
    elseif h.units ~= b.units then why = "waybill " .. b.units .. " units, hold " .. h.units
    elseif h.what ~= b.what then why = "waybill " .. b.what .. ", hold " .. h.what
    elseif not h.seal:find("intact") then why = h.seal end
    if why then out[#out + 1] = { line = i, crate = b.crate, why = why } end
  end
  return out
end

function M.waybillReport()
  local bad = M.mismatches()
  if #bad == 0 then return info("yellow", "Waybill: every crate matches (or the waybill wasn't read): look waybill, then moro stage waybill") end
  for _, m in ipairs(bad) do
    info("green", "Waybill line " .. m.line .. ", crate " .. m.crate .. ": " .. m.why)
  end
  if #bad == 1 then
    if M.auto then return send("tally " .. bad[1].crate) end   -- tally takes the crate number
    info("green", "Mismatched crate: tally " .. bad[1].crate)
  end
end

-- After the tally: north into the galley and `interrogate` each of the crew, in the order the
-- room lists them. A Patrol notice says how to spot the impostor ("Seven-Three copies what he
-- has just heard": the one whose answer repeats the answer just before theirs), then `unmask`.
M.CREW = { "Linguin", "Orzo", "Penna", "Fusill", "Rigatto" }
M.crew, M.answers = M.crew or {}, M.answers or {}
-- every answer seen on this freighter, by name, kept across tries: asked again, the crew only say
-- "Linguin has already answered you", so what they said the first time is all there is
M.heard = M.heard or {}

-- the impostor from the answers in the order asked, if the notice's rule is one we know
function M.impostor(answers, notice)
  notice = (notice or ""):lower()
  if notice ~= "" and not notice:find("copies what") then return nil, "a notice I don't know" end
  local found
  -- the first one asked has only heard your question: "Linguin repeats your question back to you"
  for _, a in ipairs(answers) do
    if a.echo then
      if found then return nil, "more than one repeats" end
      found = a.name
    end
  end
  for i = 2, #answers do
    local a, b = answers[i], answers[i - 1]
    if not a.echo and not a.unknown and not b.unknown and a.text == b.text and a.name ~= found then
      if found then return nil, "more than one repeats" end
      found = a.name
    end
  end
  if not found and answers[1] and answers[1].unknown then
    local unknown = 0
    for _, a in ipairs(answers) do if a.unknown then unknown = unknown + 1 end end
    if unknown == 1 then
      return nil, answers[1].name .. " answered before I could see it; asked first, they can only have repeated your question, so probably " .. answers[1].name
    end
  end
  return found
end

local function crewReport(names)
  cecho("\n<cyan>[moro] What the crew said:\n")
  for _, a in ipairs(M.answers) do cecho("<yellow>  " .. a.name .. ": <white>" .. a.text .. "\n") end
  if M.notice then cecho("<cyan>  Notice: <white>" .. M.notice .. "\n") end
  local who, why = M.impostor(M.answers, M.notice)
  if who then
    info("green", who .. " copied what they had just heard: unmask " .. who:lower())
    if M.auto then send("unmask " .. who:lower()) end
  else
    info("yellow", "Couldn't pick the impostor (" .. (why or "nobody repeated an answer") .. "): unmask <name> by hand, and paste me the log")
  end
end

-- the freighter from the Docking Collar up to the galley
M.TO_GALLEY = {}
for _, r in ipairs(M.HOLDS) do M.TO_GALLEY[#M.TO_GALLEY + 1] = r end
M.TO_GALLEY[#M.TO_GALLEY + 1] = { "n", "Macareni Galley" }

local ask
-- moro stage interrogate: from the galley, or from anywhere on the freighter (walks up to it), or
-- from anywhere else (flies to the Anchorage and boards first)
function M.interrogate()
  M.stop()
  if not M.where or M.where == "Macareni Galley" then return ask() end
  local walk = { walk = M.TO_GALLEY, from = "Macareni Docking Collar" }
  local leg = { walk }
  local onBoard = M.where == "Macareni Docking Collar"
  for i, r in ipairs(M.TO_GALLEY) do if r[2] == M.where then onBoard = true; break end end
  if not onBoard then
    leg = { M.space, "leave", { wait = M.IN_SPACE },
      "survey " .. M.anchorageMark .. " fly", { wait = "You have arrived at", timeout = 180 },
      "enter", { wait = "Macareni Docking Collar", timeout = 20 }, walk }
  end
  run = { active = true, tried = {}, trigs = {}, planet = "the galley", i = 1, leg = leg }
  if onBoard and M.where ~= "Macareni Docking Collar" then run.walkPos = -1 end   -- mid-route: look first
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    run.timer = tempTimer(1, function() run.timer = nil; ask() end)
  end
  info("green", onBoard and "Up to the galley to question the crew" or "Back to the Macareni freighter and up to the galley")
  nextStep()
end

ask = function()
  M.stop()
  local names = (#M.crew > 0) and M.crew or M.CREW
  M.answers = {}
  run = { active = true, tried = {}, trigs = {}, planet = "the galley" }
  info("green", "Questioning the crew: " .. table.concat(names, ", "))
  local i = 0
  local function nextName()
    i = i + 1
    local name = names[i]
    if not name then run.active = false; return crewReport(names) end
    clear()
    send("interrogate " .. name:lower())
    local function go() clear(); run.timer = tempTimer(1, function() run.timer = nil; if run.active then nextName() end end) end
    on(name .. " answers: ", go)
    on(name .. " repeats your question back", go)
    on(name .. " has already answered you", function()
      local was = M.heard[name]
      M.answers[#M.answers + 1] = was and { name = name, text = was.text, echo = was.echo }
        or { name = name, text = "(answered earlier, not seen)", unknown = true }
      go()
    end)
    timeout(15, name .. "'s answer")
  end
  nextName()
end

-- After the unmask: north from the galley to the bridge (what Boss Macareni wants isn't known yet)
function M.bridge()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the bridge", i = 1,
          leg = { { walk = { { "n", "Macareni Bridge" } }, from = "Macareni Galley" } } }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "On the Macareni Bridge with Boss Macareni")
  end
  nextStep()
end

-- `pursue merus` (it reaches him from the freighter and the Prison Planet)
function M.toMerus(why)
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "Merus", i = 1, leg = { { pursue = "merus" } } }
  run.finish = function() clear(); run.active = false; run.leg = nil end
  info("green", (why or "Back") .. ": to Merus")
  nextStep()
end
function M.wardCell() M.toMerus("Ward cell in hand") end

-- Merus: "Warden Irico needs that ward cell." Fly to the Prison Planet and walk up from the
-- Landing Pad to his office (Admission Stair, Duty Clerk's Counter, Administrative Stair)
M.TO_WARDEN = {
  { "n", "Shielded Approach" }, { "n", "Customs Apron" }, { "n", "Outer Yard" }, { "n", "Gatehouse" },
  { "n", "Escort Gate" }, { "n", "Arrival Cage" }, { "n", "Prisoner Ramp" }, { "n", "Admission Stair" },
  { "u", "Admission Hall" }, { "n", "Duty Clerk's Counter" }, { "u", "Administrative Stair" },
  { "n", "Officers' Landing" }, { "n", "Duty Office" }, { "n", "Warden's Antechamber" }, { "n", "Warden's Office" },
}
function M.warden(fromPad)
  M.stop()
  -- `pursue irico` reaches him straight from Merus's office; he takes the cell as you arrive
  local leg = { { pursue = "irico" } }
  if fromPad then leg = { { walk = M.TO_WARDEN, from = "Landing Pad" } } end
  run = { active = true, tried = {}, trigs = {}, planet = "Warden Irico", i = 1, leg = leg }
  if fromPad then run.walkPos = -1 end
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "In Warden Irico's office")
  end
  info("green", "Off to Warden Irico with the ward cell")
  nextStep()
end

function M.galley()
  M.stop()
  M.crew = {}
  run = { active = true, tried = {}, trigs = {}, planet = "the galley", i = 1,
          leg = { { walk = { { "n", "Macareni Galley" } }, from = "Secured Energy Freight Bay" } } }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    run.timer = tempTimer(1, function() run.timer = nil; M.interrogate() end)
  end
  info("green", "Crate tallied: into the galley to question the crew")
  nextStep()
end

-- moro anchorage: out into space, `survey <landmark> fly` to the Brigade Anchorage, `enter` the
-- freighter, then the waybill
M.anchorageMark = M.anchorageMark or 11
function M.anchorage()
  M.stop()
  M.waybillDue = nil
  local leg = { M.space, "leave", { wait = M.IN_SPACE },
    "survey " .. M.anchorageMark .. " fly", { wait = "You have arrived at", timeout = 180 },
    "enter", { wait = "Macareni Docking Collar", timeout = 20 } }
  run = { active = true, tried = {}, trigs = {}, planet = "the Brigade Anchorage", i = 1, leg = leg }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    run.timer = tempTimer(1, function() run.timer = nil; M.waybill() end)
  end
  info("green", "Off to the Brigade Anchorage (landmark " .. M.anchorageMark .. ")")
  nextStep()
end

-- moro waybill: from the Docking Collar, read the waybill and every crate on the way north
function M.waybill()
  M.stop()
  M.bill, M.hold = {}, {}
  local leg, prev = { "look waybill", { wait = "Stolen waybill", timeout = 10 } }, "Macareni Docking Collar"
  for _, r in ipairs(M.HOLDS) do
    leg[#leg + 1] = { walk = { r }, from = prev }
    leg[#leg + 1] = "look crates"
    leg[#leg + 1] = { wait = "Crate ", timeout = 10 }
    prev = r[2]
  end
  run = { active = true, tried = {}, trigs = {}, planet = "the freighter's holds", i = 1, leg = leg }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    M.waybillDue = nil
    M.waybillReport()
  end
  info("green", "Waybill: reading the crates along the holds")
  nextStep()
end

-- ---------------------------------------------------------------- 10. the dragon balls (Namek)
-- Merus's dragon radar: Namek's vortex, survey to Moori's Village, the shrine door east of it, Oriz
-- in the basin hall. Then `radar` on the surface: it always gives the nearest signal's distance and
-- way, so follow it; five balls lie loose ("The radar chimes...") and two lieutenants carry the
-- others ("The radar shrieks: Yuzun is here") - kill them. All seven back to Oriz, then to Merus.
local function toShrine(leg)
  leg[#leg + 1] = { survey = "Moori's Village" }
  leg[#leg + 1] = "e"
  leg[#leg + 1] = "enter"
  leg[#leg + 1] = { wait = "Dragon Clan Shrine Door" }
  leg[#leg + 1] = "n"
  leg[#leg + 1] = { wait = "Dragon Clan Basin Hall" }
  return leg
end

function M.namek()
  M.stop()
  local leg = {}
  for _, s in ipairs(TO_ATRIUM) do leg[#leg + 1] = s end
  for _, s in ipairs(M.LEGS.Namek) do
    leg[#leg + 1] = s
    if type(s) == "table" and s.wait == "You step through the portal." then break end
  end
  toShrine(leg)
  run = { active = true, tried = {}, trigs = {}, planet = "Namek", i = 1, leg = leg }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    run.timer = tempTimer(2, function()
      run.timer = nil
      if not M.auto then return info("green", "With Oriz: moro stage radar out on the surface") end
      send("s"); send("leave")
      tempTimer(2, function() if not run.active then M.radar() end end)
    end)
  end
  info("green", "Off to Namek and the dragon clan shrine")
  nextStep()
end

-- Walk the radar down: one step at a time when close, a few when far (the lieutenants move)
function M.radar()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the dragon balls", only = true }
  local h = { n = 0, steps = 0 }
  run.radar = h
  local function scan()
    clear()
    run.resume = scan
    on("Nearest signal: ", function()
      local l = line or ""
      h.steps = h.steps + 1
      if h.steps > 400 then M.stop(); return info("yellow", "Radar: lost the signal, carry on by hand") end
      local d = tonumber(l:match("Nearest signal: (%d+) square")) or 1
      local dirs = M.needle(l:match("square[s]?, ([%a ]-)%."))
      if #dirs == 0 then return send("radar") end
      local k = (d > 12 and 4) or (d > 6 and 2) or 1
      for _ = 1, k do h.n = h.n + 1; send(dirs[(h.n % #dirs) + 1]) end
      send("radar")
      timeout(60, "the radar")
    end)
    on("The radar chimes.", function() send("radar") end)
    onRe([[^The radar shrieks: (.+) is here]], function()
      local who = matches[2]
      info("yellow", "Brigade lieutenant: " .. who .. " - fighting")
      local how = (who:find("Shimorekka") and M.ki) or M.attack
      send(how .. " " .. (who:match("^(%S+)") or who):lower())
      timeout(300, "the fight with " .. who)
    end)
    on("The lieutenant falls.", function() send("radar") end)
    on("That is all seven: take them to Oriz", function()
      clear(); run.active = false
      info("green", "All seven dragon balls")
      if M.auto then run.timer = tempTimer(2, function() run.timer = nil; M.oriz() end) end
    end)
    on("The radar only finds the shrine's balls on Namek", function()
      M.stop(); info("yellow", "Radar: out on Namek's surface first (leave the shrine), then moro stage radar")
    end)
    timeout(60, "the radar")
    send("radar")
  end
  info("green", "Following the dragon radar")
  scan()
end

-- All seven: back to the shrine (pursue can't find Oriz from the surface)
function M.oriz()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "Oriz", i = 1, leg = toShrine({}) }
  run.finish = function() clear(); run.active = false; run.leg = nil end
  info("green", "Taking the seven to Oriz")
  nextStep()
end

-- The dragon stone chip: out into space, then pursue Merus
function M.stoneToMerus()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "Merus", i = 1,
          leg = { M.space, "leave", { wait = M.IN_SPACE }, { pursue = "merus" } } }
  run.finish = function() clear(); run.active = false; run.leg = nil end
  info("green", "Dragon stone in hand: back to Merus")
  nextStep()
end

-- ---------------------------------------------------------------- 11. the Brigade ship (group)
-- Space, survey to the Brigade Anchorage, enter, east along the boarding tube to the Brigade Airlock,
-- `look waybill` for the code ("Your tally names crate 846"), `hail 846`. Listen in the three coil
-- chambers (port, starboard, crown: each hums low, in the middle or high), then `shunt coil` low,
-- middle, high. Corridor guards bar the way to port and starboard. Then Majora in the mess hall
-- and Saganbo on the bridge.
local W = function(from, ...) return { walk = { ... }, from = from } end
local BP, PGW, PCC = "Boarding Passage", "Port Guard Walk", "Port Coil Chamber"
local SGW, SCC, DG, CCC = "Starboard Guard Walk", "Starboard Coil Chamber", "Drive Gallery", "Crown Coil Chamber"
M.COIL_ROOM = { port = PCC, starboard = SCC, crown = CCC }
local TO_HUB = {
  port = W(PCC, { "s", PGW }, { "s", BP }), starboard = W(SCC, { "n", SGW }, { "n", BP }), crown = W(CCC, { "d", DG }, { "w", BP }),
}
local FROM_HUB = {
  port = W(BP, { "n", PGW }, { "n", PCC }), starboard = W(BP, { "s", SGW }, { "s", SCC }), crown = W(BP, { "e", DG }, { "u", CCC }),
}
M.coils = M.coils or {}
local PITCH = { low = 1, middle = 2, high = 3 }

-- after listening: shunt the coils low, middle, high (starting from the crown chamber)
-- from the Boarding Passage: Majora in the mess hall ("Majora turns to bar your way"), then
-- Saganbo on the bridge east of it ("Saganbo, breaking beneath Moro's power is dead!")
function M.brigadeBosses()
  return {
    W(BP, { "e", DG }, { "e", "Aft Passage" }, { "n", "Brigade Mess Hall" }),
    function() return M.attack .. " majora" end,
    { wait = "Majora is dead!", timeout = 600 },
    W("Brigade Mess Hall", { "e", "Saganbo's Bridge" }),
    function() return M.attack .. " saganbo" end,
    { wait = "You receive the Brigade star chart", timeout = 600 },
  }
end

local function planShunts()
  local order = {}
  for name, pitch in pairs(M.coils) do order[#order + 1] = { name = name, pitch = pitch } end
  table.sort(order, function(a, b) return a.pitch < b.pitch end)
  if #order < 3 then M.stop(); return info("yellow", "Couldn't hear all three coils: shunt coil by hand, low, middle, high") end
  info("green", "Coils: " .. order[1].name .. " low, " .. order[2].name .. " middle, " .. order[3].name .. " high")
  local steps, at = {}, "crown"
  for _, c in ipairs(order) do
    if c.name ~= at then steps[#steps + 1] = TO_HUB[at]; steps[#steps + 1] = FROM_HUB[c.name] end
    steps[#steps + 1] = "shunt coil"
    steps[#steps + 1] = { wait = "The coil settles", timeout = 15 }
    at = c.name
  end
  steps[#steps + 1] = TO_HUB[at]
  for _, st in ipairs(M.brigadeBosses()) do steps[#steps + 1] = st end
  for i = #steps, 1, -1 do
    local st = steps[i]
    if type(st) == "function" then local f = st; steps[i] = { call = function() send(f()) end } end
    table.insert(run.leg, run.i + 1, steps[i])
  end
end

function M.brigade()
  M.stop()
  M.coils = {}
  run = { active = true, tried = {}, trigs = {}, planet = "the Brigade ship", i = 1, leg = {
    M.space, "leave", { wait = M.IN_SPACE },
    "survey " .. M.anchorageMark .. " fly", { wait = "You have arrived at", timeout = 180 },
    "enter", { wait = "Macareni Docking Collar", timeout = 20 },
    W("Macareni Docking Collar", { "e", "Macareni Coupling Chamber" }, { "e", "Enclosed Boarding Tube" },
      { "e", "Boarding Tube Pressure Joint" }, { "e", "Brigade Coupling Chamber" }, { "e", "Brigade Airlock" }),
    "look waybill", { wait = "it opens the Brigade's airlock", timeout = 10 }, { delay = 1 },
    { call = function() send("hail " .. (M.hailCode or "846")) end },
    -- (still open from a try in the last ten minutes: the hail isn't answered, east works anyway)
    { wait = "The inner hatch opens", timeout = 8, soft = true },
  } }
  local leg = run.leg
  if M.coilsDone then   -- the coils stay quiet: straight on to Majora
    leg[#leg + 1] = W("Brigade Airlock", { "e", BP })
    for _, st in ipairs(M.brigadeBosses()) do
      if type(st) == "function" then local f = st; st = { call = function() send(f()) end } end
      leg[#leg + 1] = st
    end
  else
    leg[#leg + 1] = W("Brigade Airlock", { "e", BP }, { "n", PGW }, { "n", PCC })
    leg[#leg + 1] = W(PCC, { "s", PGW }, { "s", BP }, { "s", SGW }, { "s", SCC })
    leg[#leg + 1] = W(SCC, { "n", SGW }, { "n", BP }, { "e", DG }, { "u", CCC })
    leg[#leg + 1] = { wait = "The coil here hums", timeout = 10 }
    leg[#leg + 1] = { delay = 1 }
    leg[#leg + 1] = { call = planShunts }
  end
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "Saganbo is down and the Brigade star chart is yours")
    run.timer = tempTimer(2, function() run.timer = nil; M.toMerus("Star chart") end)   -- pursue works from the ship
  end
  info("green", "Off to the Brigade ship (bring your group)")
  nextStep()
end

-- ---------------------------------------------------------------- 12. the Konats seal hall and the First Seal
-- Konats vortex, survey to Konaria Prime, north to the Konatsu pagoda gate, `enter pagoda`, north to
-- Hanaki in the Drill Hall, say drill, then answer each call ("Hanaki calls: edge.") with
-- `sever edge` (a "strike" means repeat it). Then Otherworld: up above King Kai's planet, survey to
-- Sacred Kai World, east to the old stone archway, `enter archway`, north to the Kai archivist.
function M.sealHall()
  M.stop()
  local leg = {}
  for _, s in ipairs(TO_ATRIUM) do leg[#leg + 1] = s end
  for _, s in ipairs(M.LEGS.Konats) do
    leg[#leg + 1] = s
    if type(s) == "table" and s.wait == "You step through the portal." then break end
  end
  for _, s in ipairs({ { survey = "Konaria Prime" }, "n", { wait = "A Konatsu pagoda gate stands", timeout = 15 },
      "enter pagoda", { wait = "Konatsu Seal Hall Pagoda Gate", timeout = 15 }, "n", { wait = "Konatsu Drill Hall", timeout = 15 },
      "say drill", { wait = "The eight calls join into one movement", timeout = 180 } }) do
    leg[#leg + 1] = s
  end
  run = { active = true, tried = {}, trigs = {}, planet = "Hanaki", i = 1, leg = leg }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "Hanaki's drill is done: on to the First Seal in Otherworld")
    if M.auto then run.timer = tempTimer(2, function() run.timer = nil; M.archway() end) end
  end
  info("green", "Off to Hanaki's seal hall on Konats")
  nextStep()
end

function M.archway()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the First Seal", i = 1, leg = {
    { cmds = M.otherworld }, { wait = "You fly up high above the area!", timeout = 30 },
    { survey = "Sacred Kai World" }, "e", { wait = "An old stone archway stands", timeout = 15 },
    "enter archway", { wait = "Hall of the First Seal Archway", timeout = 15 }, "n", { wait = "First Seal Antechamber", timeout = 15 },
  } }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "With the Kai archivist")
    if M.auto then run.timer = tempTimer(2, function() run.timer = nil; M.firstSeal() end) end
  end
  info("green", "Off to the First Seal (Sacred Kai World, Otherworld)")
  nextStep()
end

-- The First Seal: `look tablet` (the full word: "l tablet" shows only the stone) in the five
-- alcoves ("The second mark is the eye."), then on the Seal Floor `inscribe` the five in order and
-- go back down to the archivist (s, s, s from the Seal Floor) and say seal to him ("The five marks
-- join around the empty center. Keep your sealstone loose and say 'seal' to the archivist.").
-- Keep the sealstone loose in your inventory. A wrong mark costs sixty seconds.
M.marks = M.marks or {}
local ORDINAL = { first = 1, second = 2, third = 3, fourth = 4, fifth = 5 }
local function sealToArchivist(ANTE, UP)
  return W("Seal Floor", { "s", UP }, { "s", "Seal Stair Landing" }, { "s", ANTE }), "say seal", { delay = 3 }
end

-- (how = "say": the marks are already in, just go down and say seal to the archivist)
function M.firstSeal(how)
  M.stop()
  local ANTE, UP = "First Seal Antechamber", "Upper Alcove"
  if how == "say" then
    run = { active = true, tried = {}, trigs = {}, planet = "the archivist", i = 1,
            leg = { sealToArchivist(ANTE, UP) } }
    run.walkPos = -1
    run.finish = function()
      clear(); run.active = false; run.leg = nil
      info("green", "Seal said to the archivist")
    end
    info("green", "Down to the archivist to say seal")
    return nextStep()
  end
  M.marks = {}
  local look = function() return { "look tablet", { wait = " mark is the ", timeout = 10 } } end
  local leg = {}
  local function add(...) for _, st in ipairs({ ... }) do leg[#leg + 1] = st end end
  add(W(ANTE, { "w", "Sunken Alcove" }));                                 add(unpack(look()))
  add(W("Sunken Alcove", { "e", ANTE }, { "e", "Pillared Alcove" }));      add(unpack(look()))
  add(W("Pillared Alcove", { "w", ANTE }, { "n", "Seal Stair Landing" }, { "n", UP })); add(unpack(look()))
  add(W(UP, { "w", "Quiet Alcove" }));                                     add(unpack(look()))
  add(W("Quiet Alcove", { "e", UP }, { "e", "High Alcove" }));             add(unpack(look()))
  add(W("High Alcove", { "w", UP }, { "n", "Seal Floor" }), { delay = 1 })
  add({ call = function()
    local order = {}
    for i = 1, 5 do
      if not M.marks[i] then M.stop(); return info("yellow", "Missing the " .. i .. " mark: look tablet in each alcove, then inscribe by hand") end
      order[i] = M.marks[i]
    end
    info("green", "First Seal: " .. table.concat(order, ", "))
    for i, g in ipairs(order) do tempTimer(i, function() send("inscribe " .. g) end) end
  end }, { wait = "The five marks join around the empty center", timeout = 20 }, { delay = 1 }, sealToArchivist(ANTE, UP))
  run = { active = true, tried = {}, trigs = {}, planet = "the First Seal", i = 1, leg = leg }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "Pattern inscribed and seal said to the archivist")
  end
  info("green", "Reading the five alcove tablets")
  nextStep()
end

-- ---------------------------------------------------------------- 14. Seven-Three (group) and the tracker
-- With the seal rubbing: Merus's office, down to the Patrol Concourse, down to the Brig Corridor,
-- north to the Detention Level, where Seven-Three waits. When "his fingers drift toward your neck"
-- it answers `sever` ("Use 'sever' by itself against a warned attack": not `sever reach`). "You receive Seven-Three's copy lattice", then back to Merus.
function M.detention()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "Seven-Three", i = 1, leg = {
    -- (from anywhere: out into space first, pursue can't sense Merus from Otherworld)
    M.space, "leave", { wait = M.IN_SPACE }, { pursue = "merus" },
    W("Merus's Office", { "d", "Patrol Concourse" }, { "d", "Brig Corridor" }, { "n", "Detention Level" }),
    { call = function() send(M.attack .. " seven") end },
    { wait = "You receive Seven-Three's copy lattice", timeout = 600 },
    { delay = 2 }, { pursue = "merus" },
  } }
  run.finish = function() clear(); run.active = false; run.leg = nil end
  info("green", "Off to the Detention Level for Seven-Three")
  nextStep()
end

-- The tracker settles for three minutes: fly to the Withered Planet (landmark 13) and land
M.witheredMark = M.witheredMark or 13
function M.withered()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the Withered Planet", i = 1, leg = {
    M.space, "leave", { wait = M.IN_SPACE },
    "survey " .. M.witheredMark .. " fly", { wait = "You have arrived at", timeout = 180 },
    "land", { wait = "Cracked Landing", timeout = 20 },
  } }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    if not M.auto then return info("green", "On the Withered Planet: moro stage veins") end
    run.timer = tempTimer(1, function() run.timer = nil; M.veins() end)
  end
  info("green", "Off to the Withered Planet")
  nextStep()
end

-- ---------------------------------------------------------------- 15. The Withered Planet veins
-- The old road north from the Cracked Landing to Last Road, west past the survey stakes to the
-- Western Scar, and the three vein chambers. In each, "The vein wakes a guardian": kill it, then
-- `sever vein` and answer each "The vein calls: X" with `sever X` until "You separate the
-- stolen light". Then `pursue aoru` (the elder hands you a memory stone), `pursue merus` and east
-- into the Records Vault with the stone loose in your inventory.
M.TO_VEIN = {
  { "Cracked Landing",
    { "n", "Freight Apron" }, { "n", "Old Spaceport Road" }, { "n", "Stone Milepost" },
    { "n", "Empty Crossing" }, { "n", "Leaning Water Tower" }, { "n", "Fallen Orchard Gate" },
    { "n", "Dry Canal Bridge" }, { "n", "Broken Road" }, { "n", "White Ridge" },
    { "n", "Split Milestone" }, { "n", "Glass Bank" }, { "n", "Last Road" },
    { "w", "Abandoned Survey Stakes" }, { "w", "Western Scar" },
    { "s", "First Vein, Broken Steps" }, { "s", "First Vein, Narrow Shelf" },
    { "s", "First Vein, Rope Anchor" }, { "s", "First Vein, Descent" },
    { "d", "First Vein, Root Passage" }, { "w", "First Vein, Hand-Cut Approach" },
    { "w", "First Vein Chamber" } },
  { "First Vein Chamber",
    { "e", "First Vein, Hand-Cut Approach" }, { "e", "First Vein, Root Passage" },
    { "u", "First Vein, Descent" }, { "n", "First Vein, Rope Anchor" },
    { "n", "First Vein, Narrow Shelf" }, { "n", "First Vein, Broken Steps" },
    { "n", "Western Scar" }, { "w", "Stone Spur" }, { "w", "Survey Shelter" },
    { "w", "Haul Notch" }, { "w", "Vein Junction" },
    { "n", "Second Vein, Split Ledge" }, { "n", "Second Vein, Scree Crossing" },
    { "n", "Second Vein, Recess" }, { "n", "Second Vein, Ladder Mouth" },
    { "d", "Second Vein, White Passage" }, { "n", "Second Vein, Worked Face" },
    { "n", "Second Vein Chamber" } },
  { "Second Vein Chamber",
    { "s", "Second Vein, Worked Face" }, { "s", "Second Vein, White Passage" },
    { "u", "Second Vein, Ladder Mouth" }, { "s", "Second Vein, Recess" },
    { "s", "Second Vein, Scree Crossing" }, { "s", "Second Vein, Split Ledge" },
    { "s", "Vein Junction" }, { "s", "Third Vein, Hollow Stair" },
    { "s", "Third Vein, Failed Supports" }, { "s", "Surveyor's Ledge" },
    { "s", "Third Vein, Sheltered Shaft" }, { "d", "Third Vein, Echo Passage" },
    { "w", "Third Vein, Listening Place" }, { "w", "Third Vein Chamber" } },
}
local function elderLeg()
  return { { pursue = "aoru" }, { delay = 1 }, "say memory",
           { wait = { "Carry this stone loose", "Guardians defeated:", "Patrol keeps our memory" }, soft = true, timeout = 5 },
           { pursue = "merus" },
           "e", { wait = "The vault reads the stone", timeout = 20 }, "w",
           { wait = "Merus says, 'The veins are cut", timeout = 20 } }
end
-- from = 1 (Cracked Landing), 2 (in the first chamber, done) or 3 (in the second, done)
function M.veins(from)
  M.stop()
  from = tonumber(from) or 1
  local leg = {}
  for v = from, 3 do
    local seg = M.TO_VEIN[v]
    leg[#leg + 1] = { walk = { unpack(seg, 2) }, from = seg[1] }
    leg[#leg + 1] = { wait = "You separate the stolen light", timeout = 600 }
    leg[#leg + 1] = { delay = 1 }
  end
  for _, s in ipairs(elderLeg()) do leg[#leg + 1] = s end
  run = { active = true, tried = {}, trigs = {}, planet = "the Withered veins", i = 1, leg = leg }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    if M.autoNext("raid", function() M.raid() end) then
      return info("green", "Veins cut and the stone in the vault: on to Moro's raid (keep breathing protection on)")
    end
    info("green", "Veins cut and the stone in the vault. Moro's raid next (breathing protection): moro stage raid")
  end
  info("green", "The three veins" .. (from > 1 and (" from chamber " .. from) or ""))
  nextStep()
end
-- Moro's raid: up over the Withered Planet and `signal`; the Patrol beacon calls him out
function M.raid()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "Moro's raid", i = 1, leg = {
    M.space, "leave", { wait = M.IN_SPACE },
    "survey " .. M.witheredMark .. " fly", { wait = "You have arrived at", timeout = 180 },
    { call = function() M.raidOn = true end }, { signal = true },
  } }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    info("green", "Moro, the Sealed Sorcerer is up over the Withered Planet: fight him with your group"
      .. (M.brandHeld and " (the Kai Brand goes on him as soon as he's the World Devourer)" or ""))
  end
  info("green", "Off to the Withered Planet to signal Moro")
  nextStep()
end
-- After the raid: back to Merus for the final 'report' (Merus says it as you walk in)
-- Lost the spectrometer, the vial case, the radar...: Merus hands out another on 'lost'
function M.lost()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "Merus", i = 1, leg = {
    M.space, "leave", { wait = M.IN_SPACE }, { pursue = "merus" }, "say lost",
    { wait = { "Merus says,", "Merus tells you" }, soft = true, timeout = 8 },
  } }
  run.finish = function() clear(); run.active = false; run.leg = nil end
  info("green", "To Merus for a replacement (say lost)")
  nextStep()
end
function M.final()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the final report", i = 1, leg = {
    { pursue = "merus" }, { delay = 1 }, "say report",
    { wait = "Moro's story is complete", timeout = 30 },
  } }
  run.finish = function() clear(); run.active = false; run.leg = nil end
  info("green", "Back to Merus with the final report")
  nextStep()
end
function M.elder()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the Aoru elder", i = 1, leg = elderLeg() }
  run.finish = function()
    clear(); run.active = false; run.leg = nil
    if M.autoNext("raid", function() M.raid() end) then
      return info("green", "Veins cut and the stone in the vault: on to Moro's raid (keep breathing protection on)")
    end
    info("green", "Veins cut and the stone in the vault. Moro's raid next (breathing protection): moro stage raid")
  end
  info("green", "To the Aoru elder, then Merus's Records Vault")
  nextStep()
end

-- `signal` over the Withered Planet. Besides "The Patrol beacon finds the sorcerer" (from the log),
-- AutoQuest knows these replies: "He is right here." / "... already loose." (he's up already),
-- "... next boss reset is in N minutes" (wait and signal again) and "no Patrol clearance".
function M.signal()
  clear()
  local function up() stepDone() end
  on("The Patrol beacon finds the sorcerer", up)
  on("rises over the grey world", up)
  on("He is right here.", up)
  on("already loose.", up)
  on("next boss reset", function()
    local mins = tonumber((line or ""):match("reset is in (%d+) minute")) or 1
    clear()
    info("yellow", "Moro waits for the boss reset: signalling again in " .. mins .. " min")
    run.timer = tempTimer(math.max(5, (mins - 1) * 60 + 5), function() run.timer = nil; if run.active then M.signal() end end)
  end)
  on("no Patrol clearance", function()
    M.stop(); info("yellow", "The beacon says no Patrol clearance: finish the questline up to the raid first")
  end)
  send("signal")
  timeout(20, "the Patrol beacon")
end

-- ---------------------------------------------------------------- fights: adds and sever warnings
-- From AutoQuest's code (not seen in your logs yet): these fights summon adds it kills first,
-- in this order, before going back to the boss. moro keeps a list of the ones it has seen and
-- turns on the first that's still up; "<name> is dead!" crosses one off.
M.ADDS = {
  raid    = { { "Seven-Three's husk", "husk" }, { "Zauyogi", "zauyogi" }, { "Yunba", "yunba" },
              { "echo of Saganbo", "echo" }, { "echo of Majora", "echo" }, { "echo of Yuzun", "echo" } },
  saganbo = { { "Moro's gift sigil", "sigil" } },
  yuzun   = { { "split body", "split" } },
}
M.addsUp = M.addsUp or {}
local lastAdd = 0
local function addLine(l)
  local low = l:lower()
  for _, list in pairs(M.ADDS) do
    for _, a in ipairs(list) do
      local name = a[1]:lower()
      if low:find(name, 1, true) then
        if low:find(" is dead!", 1, true) then M.addsUp[a[1]] = nil
        elseif not low:find("^you ") then M.addsUp[a[1]] = true end
      end
    end
  end
  -- the first add still up, in priority order: turn on it (not more than every few seconds)
  if not next(M.addsUp) or not M.auto or now() - lastAdd < 4 then return end
  for _, key in ipairs({ "raid", "saganbo", "yuzun" }) do
    for _, a in ipairs(M.ADDS[key]) do
      if M.addsUp[a[1]] then
        lastAdd = now()
        send("target " .. a[2])
        return send(M.attack .. " " .. a[2])
      end
    end
  end
end

-- "Sever" warnings (Moro and Seven-Three): plain `sever` answers each one
M.SEVER = {
  "Moro opens one hand, and the stars behind him dim. Sever before the next round!",
  "The planet below splits open. Moro is about to swallow everything on him. Sever yourself loose.",
  "His copied technique lands in two rounds! Sever it!",
  "Full Copy will strike in two rounds! Sever it now!",
  "Seven-Three's fingers drift toward your neck",
}

-- ---------------------------------------------------------------- the Kai Brand (optional)
-- From AutoQuest's code, so every line here is unconfirmed until you run it. In the raid,
-- `brand moro` on Moro, the World Devourer: "The Kai brand sears into Moro's chest. Whatever he
-- stole will fall from him whole." The archivist makes it from four parts:
--   clue      on the Seal Floor `look seam` ("The first seal was never a lock."), then `say brand`
--             to the archivist ("The archivist lowers his voice. ... The cold trace lies on Vegeta.")
--   ink       the alcove tablets now also name seven older marks ("The third older mark is the
--             root."): `inscribe` all seven on the Seal Floor ("N of seven older marks are in
--             place." ... "Seven threads lift"); a wrong one costs sixty seconds
--   stone     on Namek's surface, `radar`: "Old stone: N squares, south east." to "You lift a
--             splinter" (then by Oriz in the basin hall, as AutoQuest does)
--   cord      Hanaki's `say longdrill`: twelve calls, one strike breaks it, half an hour between
--             tries; "Hanaki ... places the severance cord in your hand."
--   starlight on the world the archivist named, at night, `calibrate`: "Cold trace: N squares,
--             north." to the drained starlight ("vanishes in the daylight" = wait for night)
--   craft     back to the archivist with all four loose: "takes the four parts and begins setting
--             the mark" (twenty minutes, then once every two hours); later "folds the finished Kai
--             brand into your hand".
M.BRAND_PARTS = { "clue", "ink", "stone", "cord", "starlight", "craft" }
M.brandMarks = M.brandMarks or {}
local ORDINAL7 = { first = 1, second = 2, third = 3, fourth = 4, fifth = 5, sixth = 6, seventh = 7 }
local nextBrandPart

local function toArchivist(leg)
  for _, st in ipairs({ { cmds = M.otherworld }, { wait = "You fly up high above the area!", timeout = 30 },
      { survey = "Sacred Kai World" }, "e", { wait = "An old stone archway stands", timeout = 15 },
      "enter archway", { wait = "Hall of the First Seal Archway", timeout = 15 }, "n",
      { wait = "First Seal Antechamber", timeout = 15 } }) do leg[#leg + 1] = st end
  return leg
end
local function toSurface(leg, planet)
  for _, s in ipairs(TO_ATRIUM) do leg[#leg + 1] = s end
  for _, s in ipairs(M.LEGS[planet]) do
    leg[#leg + 1] = s
    if type(s) == "table" and s.wait == "You step through the portal." then break end
  end
  return leg
end

-- Follow "<what>: N squares, <way>." readings from `cmd` (the radar or the spectrometer)
local function follow(what, cmd, done, stops)
  clear()
  local h = { n = 0, steps = 0 }
  local function again() send(cmd); timeout(60, what) end
  run.resume = again
  on(what .. ": ", function()
    local l = line or ""
    h.steps = h.steps + 1
    if h.steps > 400 then M.stop(); return info("yellow", what .. ": lost it, carry on by hand") end
    local d = tonumber(l:match(": (%d+) square")) or 1
    local dirs = M.needle(l:match("square[s]?, ([%a ]-)%."))
    if #dirs == 0 then return again() end
    local k = (d > 12 and 4) or (d > 6 and 2) or 1
    for _ = 1, k do h.n = h.n + 1; send(dirs[(h.n % #dirs) + 1]) end
    again()
  end)
  for _, t in ipairs(done) do on(t, function() clear(); run.resume = nil; stepDone() end) end
  for t, why in pairs(stops) do
    on(t, function()
      if type(why) == "function" then return why() end
      M.stop(); info("yellow", why)
    end)
  end
  again()
end

local BRAND = {}
BRAND.clue = function()
  local ANTE, UP = "First Seal Antechamber", "Upper Alcove"
  local leg = toArchivist({})
  leg[#leg + 1] = W(ANTE, { "n", "Seal Stair Landing" }, { "n", UP }, { "n", "Seal Floor" })
  leg[#leg + 1] = "look seam"
  leg[#leg + 1] = { wait = "The first seal was never a lock.", timeout = 10 }
  leg[#leg + 1] = W("Seal Floor", { "s", UP }, { "s", "Seal Stair Landing" }, { "s", ANTE })
  leg[#leg + 1] = "say brand"
  leg[#leg + 1] = { wait = "The archivist lowers his voice.", timeout = 15 }
  leg[#leg + 1] = { delay = 2 }
  return leg, "the archivist's clue"
end
BRAND.ink = function(here)
  local ANTE, UP = "First Seal Antechamber", "Upper Alcove"
  M.brandMarks = {}
  local leg = here and {} or toArchivist({})
  local function add(...) for _, st in ipairs({ ... }) do leg[#leg + 1] = st end end
  local look = function() return "look tablet", { wait = " mark is the ", timeout = 10 } end
  -- (right after the clue we're already in the antechamber)
  add(W(ANTE, { "w", "Sunken Alcove" }), look())
  add(W("Sunken Alcove", { "e", ANTE }, { "e", "Pillared Alcove" }), look())
  add(W("Pillared Alcove", { "w", ANTE }, { "n", "Seal Stair Landing" }, { "n", UP }), look())
  add(W(UP, { "w", "Quiet Alcove" }), look())
  add(W("Quiet Alcove", { "e", UP }, { "e", "High Alcove" }), look())
  add(W("High Alcove", { "w", UP }, { "n", "Seal Floor" }), { delay = 1 })
  add({ call = function()
    for i = 1, 7 do
      if not M.brandMarks[i] then
        M.stop(); return info("yellow", "Kai Brand ink: missing the " .. i .. " older mark (say brand to the archivist first, then moro stage brand ink)")
      end
    end
    info("green", "Kai Brand ink: " .. table.concat(M.brandMarks, ", "))
    for i, g in ipairs(M.brandMarks) do tempTimer(i, function() if run.active then send("inscribe " .. g) end end) end
  end }, { wait = "Seven threads lift", timeout = 30 }, { delay = 1 })
  return leg, "the seal ink (seven older marks)"
end
BRAND.stone = function()
  local leg = toSurface({}, "Namek")
  leg[#leg + 1] = { brandFollow = "stone" }
  -- AutoQuest takes the splinter by Oriz in the basin hall before going on
  for _, st in ipairs(toShrine({})) do leg[#leg + 1] = st end
  leg[#leg + 1] = { delay = 2 }
  leg[#leg + 1] = "s"
  leg[#leg + 1] = "leave"
  return leg, "the old stone splinter on Namek"
end
BRAND.cord = function()
  local leg = toSurface({}, "Konats")
  for _, s in ipairs({ { survey = "Konaria Prime" }, "n", { wait = "A Konatsu pagoda gate stands", timeout = 15 },
      "enter pagoda", { wait = "Konatsu Seal Hall Pagoda Gate", timeout = 15 }, "n", { wait = "Konatsu Drill Hall", timeout = 15 },
      { brandCord = true } }) do leg[#leg + 1] = s end
  return leg, "Hanaki's severance cord"
end
BRAND.starlight = function()
  local world = M.brandWorld
  if not (world and M.LEGS[world]) then return nil, "the starlight: the archivist hasn't named the world yet (moro stage brand clue)" end
  local leg = toSurface({}, world)
  leg[#leg + 1] = { brandFollow = "starlight" }
  return leg, "the drained starlight on " .. world
end
BRAND.craft = function()
  local leg = toArchivist({})
  leg[#leg + 1] = { wait = { "begins setting the mark", "finished Kai brand into your hand", "mark already in your keeping",
    "setting is still in progress", "cannot be set for you twice", "finished mark remains on the setting stone" }, soft = true, timeout = 8 }
  return leg, "the archivist, to set the Kai Brand"
end

function M.brandFollow(kind)
  if kind == "stone" then
    return follow("Old stone", "radar", { "You lift a splinter", "splinter is already" }, {
      ["no second echo yet"] = "The old stone has no second echo yet (cooldown): moro stage brand stone later",
      ["Return to the archivist."] = "The archivist must renew the clue: moro stage brand clue",
      ["old stone lies on Namek"] = "The radar only finds the old stone on Namek's surface",
    })
  end
  local tries = 0
  local function daylight()
    tries = tries + 1
    clear()
    if tries > 30 then M.stop(); return info("yellow", "Still daylight: moro stage brand starlight after dark") end
    info("yellow", "The cold trace vanishes in the daylight: waiting for night (checking every minute)")
    run.timer = tempTimer(60, function() run.timer = nil; if run.active then M.brandFollow("starlight") end end)
  end
  return follow("Cold trace", "calibrate", { "drained starlight.", "already holds the cold light" }, {
    ["daylight"] = daylight,
    ["not cooled"] = "The starlight hasn't cooled yet (cooldown): moro stage brand starlight later",
    ["world the archivist named"] = "Wrong world: the cold trace is on " .. tostring(M.brandWorld),
    ["Return to the archivist."] = "The archivist must renew the clue: moro stage brand clue",
  })
end

-- Hanaki's longdrill: the calls are answered in M.line (as for the eight-call drill)
function M.brandCord()
  clear()
  local function got() clear(); stepDone() end
  on("places the severance cord in your hand", got)
  on("already hold the cord", got)
  on("One strike breaks the cord", function() M.stop(); info("yellow", "A strike broke the cord: Hanaki needs half an hour, then moro stage brand cord") end)
  on("half an hour between attempts", function() M.stop(); info("yellow", "Hanaki needs half an hour between tries: moro stage brand cord later") end)
  send("say longdrill")
  timeout(180, "Hanaki's longdrill")
end

-- moro stage brand [part]: every part still to do from `part` on (default: all, from the clue)
function M.brand(part, only)
  local start = 1
  if part then
    start = nil
    for i, p in ipairs(M.BRAND_PARTS) do if p == part then start = i end end
    if not start then return info("yellow", "Kai Brand parts: " .. table.concat(M.BRAND_PARTS, ", ")) end
  end
  M.stop()
  run = { active = true, tried = {}, trigs = {}, i = 1 }
  run.brandAt, run.brandOnly = start, only
  nextBrandPart()
end
nextBrandPart = function()
  local name = M.BRAND_PARTS[run.brandAt]
  if not name then
    clear(); run.active = false; run.leg = nil
    return info("green", "Kai Brand: every part done")
  end
  local leg, what = BRAND[name](name == "ink" and run.lastPart == "clue")
  if not leg then M.stop(); return info("yellow", "Kai Brand: " .. what) end
  run.leg, run.i, run.planet, run.lastPart = leg, 1, what, name
  run.finish = function()
    clear(); run.leg = nil
    info("green", "Kai Brand: " .. what .. " done")
    if run.brandOnly or name == "craft" then run.active = false; return end
    run.brandAt = run.brandAt + 1
    run.timer = tempTimer(2, function() run.timer = nil; if run.active then nextBrandPart() end end)
  end
  info("green", "Kai Brand: " .. what)
  nextStep()
end

-- "Sister Voll steps out of the dark at the end of the block, and the riot here has a leader."
function M.leader(name)
  if not run.active then return end
  local target = (name:match("(%S+)$") or name):lower()
  clear()
  info("yellow", "Riot leader: " .. name .. " - fighting")
  send(M.attack .. " " .. target)
  local function down()
    clear()
    run.timer = tempTimer(1, function() run.timer = nil; if run.active then nextStep() end end)
  end
  on(" goes down. ", down)
  on("The last riot leader goes down", down)
  timeout(300, "the fight with " .. name .. " to end")
end

M.MOVES = { n = true, s = true, e = true, w = true, u = true, d = true, ne = true, nw = true, se = true, sw = true,
  north = true, south = true, east = true, west = true, up = true, down = true }

-- A rival jumps you on the way: fight back, then pick the step up again (redo the pursue)
function M.rival(name)
  if not run.active or run.rival then return end
  local target = name:match("^(%S+)"):lower()
  run.rival = name
  clear()
  info("yellow", "Rival: " .. name .. " - fighting back")
  send(M.attack .. " " .. target)
  on(name .. " is dead!", function()
    run.rival = nil
    clear()
    info("green", "Rival down: back to " .. (run.planet or "the bulletins"))
    -- jumped while waiting on a step: the command before it was likely refused ("You're fighting
    -- for your life"), so send it again (not a move, though: that one went through)
    local leg, i = run.leg, run.i
    if not run.resume and leg and type(leg[i]) == "table" and leg[i].wait and i > 1 and type(leg[i - 1]) == "string"
      and not M.MOVES[leg[i - 1]] then
      run.i = i - 1
    end
    run.timer = tempTimer(1, function() run.timer = nil; if run.active then (run.resume or nextStep)() end end)
  end)
  timeout(180, "the fight with " .. name .. " to end")
end

-- ---------------------------------------------------------------- the chain between steps
-- Merus takes the report when you walk into his office: pursue him, or if you're already there,
-- step out (s, the Evidence Laboratory) and back in.
repClear = function()
  for _, i in ipairs(rep.trigs or {}) do killTrigger(i) end
  if rep.timer then killTimer(rep.timer) end
  rep = {}
end
function M.report()
  repClear()
  rep.trigs = {}
  local function onRep(text, fn) rep.trigs[#rep.trigs + 1] = tempTrigger(text, fn) end
  info("green", "All five deciphered: reporting to Merus")
  send("pursue merus")
  onRep("You have successfully tracked down Merus", repClear)
  onRep("You're already in the same room!!", function() repClear(); send("s"); send("n") end)
  rep.timer = tempTimer(90, function()
    rep.timer = nil; repClear()
    info("yellow", "Couldn't reach Merus: walk into his office (up from the Patrol Concourse)")
  end)
end

local lastBreakout, lastReady = 0, 0

-- Merus gives the next job as you walk in, but not always right after a handover: if he hasn't
-- asked for anything a few seconds after we arrive, step out (s, the Evidence Laboratory) and back in
local merusAsked, nudging = 0, false
-- (slack: seconds before now that still count, for a job he gave in the lines just before arriving)
function M.nudgeMerus(slack)
  if not M.auto or nudging then return end
  nudging = true
  local at = now() - (slack or 0)
  tempTimer(3, function()
    nudging = false
    if merusAsked >= at or run.active or (M.where and M.where ~= "Merus's Office") then return end
    send("s"); send("n")
  end)
end

-- moro start: from anywhere, up to the Galactic King on the Command Deck (Merus's office, n, d);
-- he asks for 'breakout' as you walk in and the rest chains from there
function M.start()
  M.stop()
  run = { active = true, tried = {}, trigs = {}, planet = "the Galactic King", i = 1,
          leg = { M.space, "leave", { wait = M.IN_SPACE }, { pursue = "merus" }, "n", "d" } }
  run.finish = function() clear(); run.active = false; run.leg = nil end
  info("green", "Off to the Galactic King on the Command Deck (moro stop to stop)")
  nextStep()
end

-- ---------------------------------------------------------------- every line
-- The group stages (Brigade ship, Seven-Three, Moro's raid) start by themselves too: solo is fine.
-- Once per stage in two minutes, so Merus repeating himself doesn't start it twice.
local autoStarted = {}
function M.autoNext(name, fn)
  if not M.auto then return false end
  if run.active or now() - (autoStarted[name] or -1e9) < 120 then return true end
  autoStarted[name] = now()
  tempTimer(2, function() if not run.active then fn() end end)
  return true
end

local buf, plaqueBuf, prevLine
local merusSpeech, merusParts   -- Merus's speech so far, while the game wraps it over more lines
function M.line(l)
  if type(l) ~= "string" then return end
  -- "Merus says, '... Say" / "'ready' and we beat them to it.'": the wrapped halves don't read
  -- "Say 'ready'", so once his speech closes, check it joined up (only for that)
  if l:find("^Merus says, '") then merusSpeech, merusParts = l:gsub("%s+$", ""), 1
  elseif merusSpeech then
    merusSpeech, merusParts = merusSpeech .. " " .. l:gsub("^%s+", ""):gsub("%s+$", ""), merusParts + 1
  end
  if merusSpeech and (l:find("'%s*$") or merusParts >= 6) then
    local full, parts = merusSpeech, merusParts
    merusSpeech, merusParts = nil, nil
    if parts > 1 and full:find("Say 'ready'", 1, true) then M.line(full) end
  end
  -- the room you're in: its name is the line just above "Status:"
  if l:find("^Status:") and prevLine and prevLine ~= "" then M.where = prevLine end
  prevLine = l
  -- arriving at Merus with nothing more to do there (not on the way through, as moro start is)
  if l:find("^You have successfully tracked down Merus!") and not (run.active and run.leg and run.leg[run.i + 1]) then
    M.nudgeMerus(2)
  end
  if l:find("Here is the prisoner manifest", 1, true) then   -- (the rest may wrap onto the next line)
    return send("look prisonmanifest")
  end
  if l:find("Here are the wanted bulletins", 1, true) then
    repClear()
    if not M.auto then
      return info("green", "Bulletins for Earth, Vegeta, Namek, Iceria and Konats: moro stage bulletins posts them all")
    end
    info("green", "Bulletins for Earth, Vegeta, Namek, Iceria and Konats: posting them all (moro stop to stop)")
    M.left = nil   -- Merus just handed them over: all five to post
    return tempTimer(1, function() M.bulletins() end)
  end
  if l:find("^Merus says, '.*Say 'ready'") or l:find("^Merus says, '%d+ of %d+ vials")
    or l:find("^Merus says, 'Take this") or l:find("^Merus says, 'The Patrol lifted this waybill")
    or l:find("^Merus says, 'Warden Irico needs that ward cell") or l:find("^Merus says, 'Hanaki keeps the seal hall")
    or l:find("^Merus says, 'Bring a group") or l:find("^Merus says, 'The 'tracker' needs")
    or l:find("^Merus says, 'If you still need the rubbing") then
    merusAsked = now()
  end
  -- before the questline: Merus sends you to the King
  if l:find("^Merus says, 'The chief wants you on the command deck") then
    if not M.auto then return info("green", "The Galactic King is on the Command Deck: n, d from here (or moro start)") end
    if run.active then return end
    send("n"); send("d")
    return
  end
  -- Merus hands over the spectrometer: all four worlds to bottle
  if l:find("^Merus says, 'Take this spectrometer and vial case") then
    M.vialsLeft = nil
    if not M.auto then return info("green", "moro stage vials goes to each world") end
    if run.active then return end
    info("green", "Vials: Earth, Vegeta, Iceria and Konats (moro stop to stop)")
    return tempTimer(2, function() if not run.active then M.vials() end end)
  end
  if l:find("Say 'breakout' if you will help", 1, true) then
    if not M.auto then return info("green", "say breakout to start the questline") end
    if now() - lastBreakout < 60 then return end   -- he may say it again: answer once
    lastBreakout = now()
    return send("say breakout")
  end
  if l:find("Agent Merus has the manifest", 1, true) then
    if M.auto then send("pursue merus") else info("green", "pursue merus for the manifest") end
    return
  end
  if l:find("All five names: report to Merus", 1, true) then
    if M.auto then return M.report() end
    return info("green", "All five deciphered: walk into Merus's office to report")
  end
  local landmark = l:match("The recording ends with coordinates: .-landmark (%d+)")
  if landmark then M.landmark = tonumber(landmark) end
  local color = l:match("^The (%a+) breaker stands by the core%.")
  if color then
    if not M._breakerRun then M.breakers = {} end
    M._breakerRun = true
    M.breakers[#M.breakers + 1] = color:lower()
    return
  end
  M._breakerRun = nil
  if plaqueBuf then
    if l == "" or l:find("^%[") or #plaqueBuf >= 6 then
      local text = table.concat(plaqueBuf, " ")
      plaqueBuf = nil
      M.plaque(text)
    else
      plaqueBuf[#plaqueBuf + 1] = l
      return
    end
  end
  if l:find("^The core roars back to full strength%.") then
    local blocks = l:match("from blocks (.-)%.")
    M.quiet = 0
    info("green", "Power restored" .. (blocks and (": riots in blocks " .. blocks) or ""))
    if M.auto then return tempTimer(2, function() M.riots() end) end
    return info("green", "moro stage riots walks to each block's leader")
  end
  if l:find("^Merus says, 'A Kai seal, ten million years old") then
    return info("green", "Merus has the sealstone")
  end
  if l:find("^Merus says, 'This energy did not stay where it was eaten") then
    return info("green", "Merus has the four vials")
  end
  if l:find("^Merus says, '.*Say 'ready'") then
    if not M.auto then return info("green", "say ready for Merus's next job") end
    if now() - lastReady < 60 then return end
    lastReady = now()
    return send("say ready")
  end
  if l:find("lifted this waybill off a Macareni gang courier", 1, true) then
    M.waybillDue = true
    local mark = l:match("landmark (%d+)")
    if mark then M.anchorageMark = tonumber(mark) end
    if M.auto then
      info("green", "Off to the Macareni freighter (you need to breathe in vacuum; moro stop to stop)")
      return tempTimer(2, function() if not run.active then M.anchorage() end end)
    end
    return info("green", "Next: the Macareni freighter at the Brigade Anchorage (landmark " .. M.anchorageMark .. "; you need to breathe in vacuum): moro stage anchorage")
  end
  if l == "Macareni Docking Collar" and M.waybillDue and M.auto and not run.active then
    M.waybillDue = nil
    return tempTimer(1, function() if not run.active then M.waybill() end end)
  end
  if l:find("^Stolen waybill") then M.bill, M.billOpen = {}, true; return end
  local crate, units, what, rest = l:match("^Crate (%d+), (%d+) units, ([^%.]-)%.%s*(.*)$")
  if crate then
    if rest == "" and M.billOpen then
      M.bill[#M.bill + 1] = { crate = crate, units = tonumber(units), what = what }
    elseif rest ~= "" then
      M.hold[crate] = { units = tonumber(units), what = what, seal = rest }
    end
    return
  end
  M.billOpen = nil
  if l:find("does not match the hold%. You circle it on the waybill") then
    if M.auto then return tempTimer(1, function() if not run.active then M.galley() end end) end
    return info("green", "moro stage galley questions the crew")
  end
  if l:find("Boss Macareni is on the bridge, north of the galley", 1, true) then
    M.heard = {}
    if M.auto then
      info("green", "Seven-Three unmasked: up to the bridge for Boss Macareni")
      return tempTimer(1, function() if not run.active then M.bridge() end end)
    end
    return info("green", "Seven-Three unmasked: Boss Macareni is on the bridge, moro stage bridge")
  end
  if l:find("^Boss Macareni heaves himself out of the captain's chair") then
    if M.auto then send(M.attack .. " macareni") end
    return
  end
  if l:find("^Macareni drops a humming ward cell") then
    if not M.auto then return info("green", "Ward cell: pursue merus") end
    return tempTimer(2, function() if not run.active then M.wardCell() end end)
  end
  if l:find("^Irico reads the restored log aloud") then
    if not M.auto then return info("green", "Take the log to Merus: pursue merus") end
    return tempTimer(2, function() if not run.active then M.toMerus("Irico's log") end end)
  end
  if l:find("^Merus says, 'Saganbo's crew filed a flight plan for Namek") then
    return info("green", "Merus has Irico's log")
  end
  if l:find("^Merus says, 'Take this dragon radar") then
    if not M.auto then return info("green", "Next: Namek's dragon clan shrine (east of Moori's Village): moro stage namek") end
    return tempTimer(2, function() if not run.active then M.namek() end end)
  end
  if l:find("^Merus says, 'A chip of the dragon stone") then
    info("green", "Merus has the dragon stone chip")
    if M.auto and now() - lastReady >= 60 then lastReady = now(); send("say ready") end
    return
  end
  if l:find("^The drive is steady%.") then M.coilsDone = true; return end
  if l:find("^Merus says, 'Then we learn how to pull a world back out of him") then
    return info("green", "Merus has the Brigade star chart")
  end
  if l:find("^Merus says, 'Hanaki keeps the seal hall on Konats") then
    if not M.auto then return info("green", "Next: Hanaki's seal hall on Konats: moro stage sealhall") end
    return tempTimer(2, function() if not run.active then M.sealHall() end end)
  end
  for _, w in ipairs(M.SEVER) do
    if l:find(w, 1, true) then return send("sever") end
  end
  addLine(l)
  -- the Kai Brand
  local world = l:match("The cold trace lies on (%a+)%.")
  if world then M.brandWorld = world; M.save(); info("green", "Kai Brand: the cold trace is on " .. world) end
  local onth, oglyph = l:match("^The (%a+) older mark is the (%a+)%.")
  if onth and ORDINAL7[onth] then M.brandMarks[ORDINAL7[onth]] = oglyph; return end
  if l:find("wrong older mark breaks the pattern", 1, true) or l:find("mistaken marks need sixty seconds", 1, true) then
    if run.active and run.lastPart == "ink" then M.stop() end
    return info("yellow", "Kai Brand ink: wrong mark. Wait sixty seconds, then moro stage brand ink")
  end
  if l:find("begins setting the mark", 1, true) then
    M.brandReadyAt = now() + 1200
    return info("green", "Kai Brand: the archivist is setting it, ready in twenty minutes (then moro stage brand craft)")
  end
  if l:find("finished Kai brand into your hand", 1, true) or l:find("mark already in your keeping", 1, true) then
    M.brandHeld = true; M.save()
    return info("green", "Kai Brand in hand: keep it loose. In Moro's raid it goes on him by itself (brand moro)")
  end
  if l:find("finished mark remains on the setting stone", 1, true) then
    return info("yellow", "Kai Brand is done but your inventory is full: make room, then moro stage brand craft")
  end
  if l:find("setting is still in progress", 1, true) then
    return info("yellow", "Kai Brand: still being set" .. (M.brandReadyAt and (", about " .. math.max(0, math.ceil((M.brandReadyAt - now()) / 60)) .. " min left") or ""))
  end
  if l:find("cannot be set for you twice within two hours", 1, true) then
    return info("yellow", "Kai Brand: the archivist sets one every two hours")
  end
  if l:find("The Kai brand sears into Moro's chest", 1, true) or l == "He already bears the brand." then
    M.branded = true; M.brandHeld = nil; M.save()
    return info("green", "Kai Brand is on Moro")
  end
  if M.brandHeld and M.auto and not M.branded and l:find("Moro, the World Devourer", 1, true)
     and (M.brandTries or 0) < 3 and now() - (M.brandLast or 0) >= 5 then
    M.brandTries, M.brandLast = (M.brandTries or 0) + 1, now()
    send("brand moro")
  end
  -- fought by hand (no run): take the lattice to Merus all the same
  if l:find("^You receive Seven%-Three's copy lattice") then
    if not M.auto or run.active then return end
    return tempTimer(3, function() if not run.active then M.toMerus("Copy lattice") end end)
  end
  if l:find("^Then Merus comes through: When you are clear, bring your final 'report'") then
    M.raidOn, M.addsUp, M.branded, M.brandTries = nil, {}, nil, nil
    return info("green", "Moro is down. Loot up, then moro stage final (pursues Merus and says report)")
  end
  if l:find("Your final 'report', when you are ready%.") then
    if M.auto and not (run.active and run.planet == "the final report") then send("say report") end
    return
  end
  if l:find("^Moro's story is complete for this remort") then
    return info("green", "The Moro questline is done for this remort")
  end
  if l:find("^Merus says, 'The veins are cut") then
    if M.autoNext("raid", function() M.raid() end) then return info("green", "On to Moro's raid (keep breathing protection on)") end
    return info("green", "Moro's raid: breathing protection, then moro stage raid (flies up over the Withered Planet and signals)")
  end
  if l:find("^The vein wakes a guardian%.") then
    if run.active and run.planet == "the Withered veins" then send(M.attack .. " husk") end
    return
  end
  if l:find("^Your guardian falls%. This chamber still needs its vein severed") then
    if run.active and run.planet == "the Withered veins" then send("sever vein") end
    return
  end
  local vcall = l:match("^The vein calls: (%a+)%. Answer 'sever")
  if vcall then return send("sever " .. vcall) end
  if l:find("^Merus says, 'If you still need the rubbing") then
    if M.autoNext("detention", function() M.detention() end) then return info("green", "On to Seven-Three on the Detention Level") end
    return info("green", "Seven-Three is on the Detention Level: down twice from Merus, then north: moro stage detention")
  end
  if l:find("^Merus says, 'The copy has shown us how to find its master") then
    return info("green", "Keep the dragon chip, star chart, seal rubbing and copy lattice loose (not in a bag) for Merus's tracker")
  end
  if l:find("^Merus says, 'The 'tracker' needs three minutes to settle") then
    local mark = l:match("landmark (%d+)")
    if mark then M.witheredMark = tonumber(mark) end
    if M.auto and now() - lastReady >= 60 then
      lastReady = now()
      send("say tracker")
      return tempTimer(3, function() if not run.active then M.withered() end end)
    end
    return info("green", "say tracker, then moro stage withered")
  end
  local nth, glyph = l:match("^The (%a+) mark is the (%a+)%.")
  if nth and ORDINAL[nth] then M.marks[ORDINAL[nth]] = glyph; return end
  if l:find("^The wrong mark breaks the pattern") then
    if run.active and run.planet == "the First Seal" then M.stop() end
    return info("yellow", "Wrong mark: wait sixty seconds, then moro stage seal")
  end
  local call = l:match("^Hanaki calls: (%a+)%.") or l:match("^A strike%. Repeat 'sever (%a+)'") or l:match("^Current call: (%a+)%.")
  if call then return send("sever " .. call) end
  if l:find("current call still has its deadline", 1, true) then return send("sever") end
  -- the seal said: "The stone belongs to this seal. Take its pattern to the Patrol's Detention Level
  -- with your group, then report to Merus. Keep it for the tracker."
  if l:find("^the Kai archivist says, 'The stone belongs to this seal") then
    if M.autoNext("detention", function() M.detention() end) then
      return info("green", "First Seal done: on to Seven-Three on the Detention Level (keep the rubbing for the tracker)")
    end
    return info("green", "First Seal done. Next: Seven-Three on the Detention Level: moro stage detention (keep the rubbing for the tracker)")
  end
  if l:find("^Merus says, 'Bring a group%. Take the boarding tube east") then
    if M.autoNext("brigade", function() M.brigade() end) then return info("green", "On to the Brigade ship") end
    return info("green", "Next: the Brigade ship: moro stage brigade")
  end
  local code = l:match("^Your tally names crate (%d+); it opens the Brigade's airlock")
  if code then M.hailCode = code; return end
  local coil = l:match("^The (%a+) drive coil waits here%.")
  if coil then M.coilAt = coil; return end
  local hum = l:match("^The coil here hums (%a+)") or (l:find("^The coil here hums in the middle") and "middle")
  if hum == "in" then hum = "middle" end
  if hum and M.coilAt and PITCH[hum] then M.coils[M.coilAt] = PITCH[hum]; return end
  if l:find("^The corridor guard turns to bar your way") then
    if run.active then send(M.attack .. " guard") end
    return
  end
  if l:find("^The corridor guard falls%. This watch is clear") then
    if run.active and run.leg then
      tempTimer(1, function() if run.active and run.leg then run.walkPos = -1; nextStep() end end)
    end
    return
  end
  if l:find("^Oriz lays the seven in the basin's hollows") then
    if not M.auto then return info("green", "Dragon stone chip: take it to Merus (moro stage stone)") end
    return tempTimer(2, function() if not run.active then M.stoneToMerus() end end)
  end
  if l:find("^Merus says, 'Warden Irico needs that ward cell") then
    if not M.auto then return info("green", "moro stage warden takes the ward cell to Warden Irico") end
    return tempTimer(2, function() if not run.active then M.warden() end end)
  end
  if l == "Macareni Galley" then M.crew = {} end
  -- "Linguin sets down his polishing rag. To question him, use 'interrogate linguin'."
  local who = l:match("^(%u%a+) .-use 'interrogate %a+'%.$")
  if who then
    for _, n in ipairs(M.crew) do if n == who then return end end
    M.crew[#M.crew + 1] = who
    return
  end
  local notice = l:match("^A Patrol notice is taped to the galley wall: (.+)$")
  if notice then M.notice = notice; return end
  local name, said = l:match("^(%u%a+) answers: (.+)$")
  if name then
    M.answers[#M.answers + 1] = { name = name, text = said }
    M.heard[name] = M.answers[#M.answers]
    return
  end
  local echo = l:match("^(%u%a+) repeats your question back to you")
  if echo then
    M.answers[#M.answers + 1] = { name = echo, text = "(repeats your question)", echo = true }
    M.heard[echo] = M.answers[#M.answers]
    return
  end
  if l:find("^Merus says, '%d+ of %d+ vials%. Still to bottle:") then
    M.vialsLeft = M.parseLeft(l, "bottle")
    if run.active then return end
    if not M.auto then return info("green", "moro stage vials goes to each world still to bottle") end
    info("green", "Vials still to bottle: " .. table.concat(M.vialsLeft or {}, ", ") .. " (moro stop to stop)")
    return tempTimer(2, function() if not run.active then M.vials() end end)
  end
  local leader = l:match("^(.-) steps out of the dark at the end of the block")
  if leader then return M.leader(leader) end
  local quiet = l:match(" goes down%. (%d+) of %d+ blocks quiet")
  if quiet then M.quiet = tonumber(quiet); return end
  if l:find("^The last riot leader goes down") then M.quiet = 3; return end
  local clues = l:match("^Breaker order for today:%s*(.*)$")
  if clues then plaqueBuf = { clues }; return end
  local rival = l:match("^(.-) flies out of nowhere and attacks you!")
    or l:match("^The sky splits open as (.-) crashes down upon you")
  if rival then return M.rival(rival) end
  if l:find("^%s*Prisoner manifest%.") then buf = { l }
  elseif buf then buf[#buf + 1] = l
  else return end
  local text = table.concat(buf, " ")
  if text:find("%d+ of %d+ deciphered") then buf = nil; return M.readManifest(text) end
  if #buf >= 6 then buf = nil end   -- not a manifest after all
end

-- ---------------------------------------------------------------- `moro` alias
-- The stages, in questline order: `moro stages` lists them, `moro stage <name> [arg]` runs one
M.STAGES = {
  { "start",       "From anywhere: up to the Galactic King on the Command Deck to begin",   function() M.start() end },
  { "manifest",    "Decipher the five names on the prisoner manifest",                     function() M.decipher() end },
  { "report",      "Walk into Merus's office to report the names",                         function() M.report() end },
  { "bulletins",   "Post the wanted bulletins at every spaceport still to do [planet]",    function(a) M.bulletins(a) end },
  { "comms",       "The Station's comms deck for the recorded transmission",               function() M.comms() end },
  { "prison",      "Fly to the Prison Planet, walk to the Power Core, solve the plaque",   function() M.prison() end },
  { "core",        "Already on the Prison Planet: walk on to the Power Core",              function() M.prison(true) end },
  { "riots",       "Kill the riot leaders in blocks B, D and C",                           function() M.riots() end },
  { "vault",       "Past Warden Irico to Moro's Vault, get the sealstone, back to Merus",  function() M.vault() end },
  { "merus",       "pursue merus to hand in the sealstone",                                function() M.merus() end },
  { "vials",       "Bottle a vial on each world still to do [planet]",                     function(a) M.vials(a) end },
  { "hunt",        "Already on a world's surface map: find the grey patch from here",      function() M.huntHere() end },
  { "anchorage",   "Fly to the Brigade Anchorage and board the Macareni freighter",        function() M.anchorage() end },
  { "waybill",     "On the Docking Collar: check every crate, tally the odd one",          function() M.waybill() end },
  { "galley",      "After the tally: into the galley to question the crew",                function() M.galley() end },
  { "interrogate", "In the galley: question the crew and unmask the impostor",             function() M.interrogate() end },
  { "bridge",      "After the unmask: north from the galley to Boss Macareni on the bridge", function() M.bridge() end },
  { "wardcell",    "With Boss Macareni's ward cell: pursue merus",                         function() M.wardCell() end },
  { "warden",      "pursue irico with the ward cell, then his log back to Merus",          function() M.warden() end },
  { "wardenpad",   "Already on the Prison Planet: walk on up to Warden Irico's office",     function() M.warden(true) end },
  { "namek",       "With Merus's dragon radar: Namek, the shrine east of Moori's Village, Oriz", function() M.namek() end },
  { "radar",       "On Namek's surface: follow the radar to all seven balls, kill the lieutenants", function() M.radar() end },
  { "oriz",        "All seven: back to Oriz in the dragon clan shrine",                     function() M.oriz() end },
  { "stone",       "With the dragon stone chip: out into space and pursue Merus",            function() M.stoneToMerus() end },
  { "brigade",     "Group: the Brigade ship - airlock code, the three coils low/middle/high, Majora, Saganbo", function() M.brigade() end },
  { "sealhall",    "Konats: Hanaki's seal hall north of Konaria Prime, the sever drill",       function() M.sealHall() end },
  { "archway",     "Otherworld: survey to Sacred Kai World, the archway east of it, the Kai archivist", function() M.archway() end },
  { "seal",        "At the Kai archivist: read the five alcove tablets, inscribe them on the Seal Floor, back down, say seal [say = just that last bit]", function(a) M.firstSeal(a) end },
  { "detention",   "Group: Seven-Three on the Detention Level (below Merus), then back to Merus", function() M.detention() end },
  { "withered",    "While the tracker settles: fly to the Withered Planet (landmark 13) and land", function() M.withered() end },
  { "veins",       "Withered Planet: the three vein chambers, kill + sever each, then the elder [2|3 = from that chamber]", function(a) M.veins(a) end },
  { "elder",       "After the veins: pursue the Aoru elder, then Merus and his Records Vault", function() M.elder() end },
  { "raid",        "Group + breathing protection: over the Withered Planet, signal, Moro rises", function() M.raid() end },
  { "final",       "After Moro's raid: pursue merus and say report to close the questline", function() M.final() end },
  { "brand",       "Optional Kai Brand for the raid: clue, ink, stone, cord, starlight, craft [part = from there; part only = just it]", function(a)
      local part, only = (a or ""):match("^(%a*)%s*(%a*)$")
      M.brand(part ~= "" and part or nil, only == "only") end },
  { "lost",        "Lost a quest item: pursue merus and say lost for a new one",            function() M.lost() end },
}
local STAGE = {}
for _, st in ipairs(M.STAGES) do STAGE[st[1]] = st end

M.HELP = {
  { "moro start",              "Go up to the Galactic King (Command Deck): each stage then runs by itself and chains to the next" },
  { "moro stages",             "Every stage, in order" },
  { "moro stage <name> [arg]", "Run a stage now (e.g. moro stage riots, moro stage vials Iceria)" },
  { "moro auto [on|off]",      "Chain every stage by itself (default on; off only shows the next command)" },
  { "moro decode a d <words>", "Decode words by hand with a key" },
  { "moro space <cmd>",        "Command that takes you somewhere you can leave into space (default crecall)" },
  { "moro otherworld <cmds>",  "Commands (;-separated, aliases work) to get above King Kai's planet (default recall;fly;fly)" },
  { "moro attack <cmd>",       "Attack used on rivals and escapees (default de)" },
  { "moro ki <cmd>",           "A ki attack for Shimorekka, whom blows don't hurt (default: the attack above)" },
  { "moro brand",              "The optional Kai Brand (moro stage brand): status, and what it does" },
  { "moro stop",               "Stop whatever is running" },
  { "moro update",             "Update MoroQuest to the latest release" },
}
function M.help()
  cecho("\n<cyan>Moro questline (moro):\n")
  for _, h in ipairs(M.HELP) do cecho(string.format("  <yellow>%-25s<white>%s\n", h[1], h[2])) end
end

function M.stage(name, arg)
  local st = STAGE[(name or ""):lower()]
  if not st then return info("red", "No stage '" .. tostring(name) .. "': see moro stages") end
  st[3](arg)
end

function M.command(c, arg)
  if c == "stages" then
    cecho("\n<cyan>Moro questline stages (moro stage <name>):\n")
    for i, st in ipairs(M.STAGES) do cecho(string.format("  <white>%2d <yellow>%-12s<white>%s\n", i, st[1], st[2])) end
  elseif c == "stage" then
    if not arg then return info("yellow", "moro stage <name> [arg]: see moro stages") end
    local name, rest = arg:match("^(%S+)%s*(.-)$")
    M.stage(name, rest ~= "" and rest or nil)
  -- the old one-word commands still work
  elseif STAGE[c or ""] then STAGE[c][3](arg)
  elseif c == "decipher" or c == "go" then M.decipher()
  elseif c == "auto" then
    if arg == "on" then M.auto = true elseif arg == "off" then M.auto = false else M.auto = not M.auto end
    info("white", "Auto: " .. (M.auto and "on, every step chains by itself" or "off, it only shows the next command"))
  elseif c == "decode" and arg then
    local from, to, words = arg:match("^(%a)%s+(%a)%s+(.+)$")
    if not from then return info("yellow", "moro decode <letter> <reads as> <words>, e.g. moro decode a d Ydqwd") end
    local out = {}
    for w in words:gmatch("[^,%s]+") do out[#out + 1] = M.decode(w, from, to) end
    info("green", table.concat(out, ", "))
  elseif c == "bulletins" or c == "post" then M.bulletins(arg)
  elseif c == "comms" or c == "transmission" then M.comms()
  elseif c == "prison" then M.prison()
  elseif c == "core" then M.prison(true)
  elseif c == "riots" or c == "riot" then M.riots()
  elseif c == "vault" or c == "sealstone" then M.vault()
  elseif c == "merus" then M.merus()
  elseif c == "vials" or c == "vial" then M.vials(arg)
  elseif c == "hunt" or c == "calibrate" then M.huntHere()
  elseif c == "waybill" or c == "crates" then M.waybill()
  elseif c == "anchorage" or c == "freighter" then M.anchorage()
  elseif c == "galley" then M.galley()
  elseif c == "interrogate" or c == "crew" then M.interrogate()
  elseif c == "space" and arg then M.space = arg; info("white", "To space: " .. arg .. ", then leave")
  elseif c == "otherworld" and arg then M.otherworld = arg; info("white", "Above King Kai's planet: " .. arg)
  elseif c == "attack" and arg then M.attack = arg; info("white", "Rival attack: " .. arg)
  elseif c == "ki" and arg then M.ki = arg; M.save(); info("white", "Ki attack for Shimorekka: " .. arg)
  elseif c == "brand" and not arg then
    info("white", "Kai Brand: " .. (M.brandHeld and "in hand, goes on Moro in the raid" or "not in hand")
      .. (M.brandWorld and (". Cold trace world: " .. M.brandWorld) or "")
      .. ". moro stage brand makes it (clue, ink, stone, cord, starlight, craft)")
  elseif c == "brand" then M.brand(arg)
  elseif c == "lost" then M.lost()
  elseif c == "stop" then M.stop()
  else M.help() end
end

-- ---------------------------------------------------------------- Gumshoe's `gum repeat`
-- A repeat case would walk you off mid-stage (in the log: instant transmission away from a vein's
-- `sever` call). While a stage runs, hold the case; let it go once moro has been idle a few seconds
-- (the gap between chained stages is shorter than that).
local function gum() return type(_G.gum) == "table" and _G.gum or nil end
function M.gumshoeStarting()
  local g = gum()
  if not (run.active and g and g.hold) then return end
  g.hold("MoroQuest", 3600)
  info("cyan", "Gumshoe's next case waits until this stage is done")
  local idle = 0
  local function check()
    if run.active then idle = 0 else idle = idle + 1 end
    if idle >= 3 then return g.release("MoroQuest") end
    tempTimer(2, check)
  end
  tempTimer(2, check)
end
if type(registerNamedEventHandler) == "function" then
  registerNamedEventHandler("MoroQuest", "moro gumshoe starting", "gumshoe.repeat.starting", function() M.gumshoeStarting() end)
end
M.load()
