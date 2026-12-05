-- Cumber: Chief Rusk's containment assignment on the Prison Planet. Type `cumber help`.
-- Pursues Rusk, takes the assignment, studies the records, reads the west and east service plates,
-- inspects the cooling loop and vents the coupler, then solves the three load cards at the
-- restraint workshop rig and hands the coupler back to Rusk (500,000 zenni and 40 tokens).
-- `cumber fight` then fights Cumber's containment echo in Cumber's Confinement (25 billion base PL).
cumber = cumber or {}
local C = cumber

C.attack = C.attack or "de"   -- used on rivals that jump you
C.travel = C.travel or "crecall;leave"  -- gets you into space before `pursue rusk` (`cumber travel`)
C.per    = C.per or { west = 2, east = 3 }  -- load units per notch; the plates say so, and are re-read
local FILE = (type(getMudletHomeDir) == "function" and getMudletHomeDir() or ".") .. "/cumber.lua"

local function info(color, msg) cecho("\n<" .. color .. ">[cumber] " .. msg .. "\n") end
local function save()
  if type(table.save) == "function" then pcall(table.save, FILE, { attack = C.attack, travel = C.travel }) end
end
do
  local t = {}
  if type(table.load) == "function" and io.open(FILE) then pcall(table.load, FILE, t) end
  if t.attack then C.attack = t.attack end
  if t.travel then C.travel = t.travel end
end

local WORDS = { zero = 0, one = 1, two = 2, three = 3, four = 4, five = 5, six = 6, seven = 7, eight = 8, nine = 9, ten = 10 }

-- ---------------------------------------------------------------- the route
-- From Rusk (Guard Withdrawal Post) round the containment level and back.
-- go = a step and the room it reaches; cmd = sent here, done when a line starts with `ok`.
local PREP = {
  { go = "e", room = "Evacuation Stair" },
  { go = "d", room = "Evacuation Landing" },
  { go = "e", room = "Containment Records" },
  { cmd = "study containment", ok = "The failures share a mistake" },
  { go = "s", room = "Western Suppressor Chamber" },
  { go = "s", room = "Western Coil Access" },
  { cmd = "read west plate", ok = "The western service plate" },
  { go = "n", room = "Western Suppressor Chamber" },
  { go = "e", room = "Western Feed Gallery" },
  { go = "e", room = "Inner Guard Passage" },
  { go = "e", room = "Observation Stair" },
  { go = "e", room = "Eastern Coil Access" },
  { cmd = "read east plate", ok = "The eastern service plate" },
  { go = "n", room = "Eastern Suppressor Chamber" },
  { go = "w", room = "Eastern Feed Gallery" },
  { go = "w", room = "Coolant Return Chamber" },
  { go = "n", room = "Southern Cooling Walk" },
  { go = "n", room = "Cooling Pump Station" },
  { go = "w", room = "Northern Cooling Walk" },
  { cmd = "inspect cooling loop", ok = "The live cooling circuit" },
  { cmd = "vent coupler", ok = "You bleed the disconnected test hose" },
  { go = "w", room = "Restraint Workshop" },
}
-- Card 2 or 3 already on the coupler: the prep is done, go straight to the workshop
local TO_RIG = {
  { go = "e", room = "Evacuation Stair" },
  { go = "d", room = "Evacuation Landing" },
  { go = "e", room = "Containment Records" },
  { go = "n", room = "Suppressor Issue Room" },
  { go = "n", room = "Restraint Workshop" },
}
-- `loadtest coupler` says the setup isn't done: back to the records room and do the prep from there
local TO_RECORDS = {
  { go = "s", room = "Suppressor Issue Room" },
  { go = "s", room = "Containment Records" },
}
local TO_RUSK = {
  { go = "s", room = "Suppressor Issue Room" },
  { go = "s", room = "Containment Records" },
  { go = "w", room = "Evacuation Landing" },
  { go = "u", room = "Evacuation Stair" },
  { go = "w", room = "Guard Withdrawal Post" },
}
C.PREP, C.TO_RIG, C.TO_RUSK, C.TO_RECORDS = PREP, TO_RIG, TO_RUSK, TO_RECORDS

-- ---------------------------------------------------------------- the cards
-- "Card 1 calls for west 6 load units and east 12." -> west notch 3, east notch 4
function C.parseCard(l)
  local n, w, e = l:match("^Card (%d) calls for west (%d+) load units and east (%d+)")
  if n then return tonumber(n), tonumber(w), tonumber(e) end
end
function C.notches(w, e)
  local wn, en = w / C.per.west, e / C.per.east
  if wn % 1 ~= 0 or en % 1 ~= 0 or wn < 0 or wn > 5 or en < 0 or en > 5 then return end
  return math.floor(wn), math.floor(en)
end

-- ---------------------------------------------------------------- the run
local run = {}
local function setTimer(secs, fn)
  if run.timer then killTimer(run.timer) end
  run.timer = tempTimer(secs, function() run.timer = nil; if run.active then fn() end end)
end
local function stopTimer() if run.timer then killTimer(run.timer); run.timer = nil end end

function C.stop(quiet)
  local was = run.active
  stopTimer()
  if run.fightTimer then killTimer(run.fightTimer) end
  run = {}
  if was and not quiet then info("yellow", "Stopped") end
end
local function fail(msg) C.stop(true); info("red", msg .. " - stopped") end

local function waitFor(what, secs, handler, onTimeout)
  run.wait, run.handler = what, handler
  setTimer(secs, onTimeout or function() fail("Timed out waiting for " .. what) end)
end

local pursue, takeAssignment, checkCoupler, walk, rig, handIn, toRusk

-- The assignment is done (handed in now, or Rusk says it already is): on to `run.after`
-- (the Cumber fight, when that's what sent us here), or stop
local function qualified(msg)
  local after = run.after
  run.after = nil
  if after then info("green", msg); return after() end
  C.stop(true); info("green", msg)
end

-- Rusk wants the coupler loose in your inventory ("Make room in your hands", "Keep your kit loose";
-- AutoQuest lines, unconfirmed in our logs). Take it off once and ask again; then it's up to you.
local function loosen(l)
  if run.loosened then
    fail("Rusk wants the test coupler loose in your inventory (not worn, not in a bag): " .. l)
    return
  end
  run.loosened = true
  info("yellow", "Rusk wants the coupler loose: taking it off and asking again")
  send("remove testcoupler")
  setTimer(1, takeAssignment)
end

pursue = function()
  run.stage = "pursue"
  send("pursue rusk")
  waitFor("Chief Rusk", 120, function(l)
    if l == "You have successfully tracked down Chief Rusk!" or l == "You're already in the same room!!" then
      takeAssignment(); return true
    elseif l == "You sense no ki." then
      fail("Can't sense Rusk from here: check `cumber travel` (now: " .. (C.travel ~= "" and C.travel or "none") .. ")")
      return true
    end
  end)
end

takeAssignment = function()
  run.stage = "assignment"
  send("say containment")
  -- Rusk explains it all ("'Study containment' in the records room..."), or once you've had that,
  -- "Bring me a coupler that has passed all three cards..."; carry on either way
  waitFor("Rusk's instructions", 4, function(l)
    if l:find("^Chief Rusk says, ''Study containment'") or l:find("^Chief Rusk says, 'Bring me a coupler") then
      checkCoupler(); return true
    end
    -- done lately: "This work is complete. You can help again in about 23 minutes. Ask about
    -- 'containment' when the wait is over." (seen in a log); "qualification remains on file" (AutoQuest)
    if l:find("This work is complete.", 1, true) or l:find("qualification remains on file", 1, true) then
      local mins = l:match("help again in about (%d+) minute")
      qualified("Rusk says the containment assignment is already done" .. (mins and (" (again in about " .. mins .. " minutes)") or ""))
      return true
    end
    if l:find("^Chief Rusk says, 'Three load records") then
      qualified("Containment assignment done: Rusk pays 500,000 zenni and 40 tokens"); return true
    end
    if l:find("Make room in your hands", 1, true) or l:find("Keep your kit loose", 1, true) then loosen(l); return true end
  end, function() checkCoupler() end)
end

-- `look testcoupler` says which card is up. Before the records are studied it says
-- "'Study containment' in the records room before interpreting a quiet coil." instead: do the prep.
checkCoupler = function()
  run.stage = "coupler"
  send("look testcoupler")
  waitFor("the test coupler", 4, function(l)
    local n = C.parseCard(l)
    if n then
      info("white", "Coupler on card " .. n)
      if n == 1 then walk(PREP, rig) else walk(TO_RIG, rig) end
      return true
    end
    if l:find("^'Study containment' in the records room") then walk(PREP, rig); return true end
    -- AutoQuest line, unconfirmed: the cards are signed already, so just hand it in
    if l:find("Three signed test cards certify the coupler", 1, true) then
      info("white", "The coupler's cards are already signed"); handIn(); return true
    end
  end, function() walk(PREP, rig) end)
end

walk = function(route, done, from)
  run.stage, run.route, run.step, run.done = "walk", route, from or 0, done
  local function nextStep()
    run.step = run.step + 1
    local s = route[run.step]
    if not s then return done() end
    if s.go then
      send(s.go)
      waitFor(s.room, 15, function(l)
        if l == s.room then nextStep(); return true end
        if l == "Alas, you cannot go that way..." then
          fail("Couldn't go " .. s.go .. " towards " .. s.room); return true
        end
      end)
    else
      send(s.cmd)
      waitFor("'" .. s.cmd .. "'", 15, function(l)
        if l:find(s.ok, 1, true) == 1 then
          local side, word = l:match("each (%a+) notch supplies (%a+) load units")
          if side and C.per[side] and WORDS[word] then C.per[side] = WORDS[word] end
          nextStep(); return true
        end
        if l:find(" not here%.$") then fail("'" .. s.cmd .. "' isn't done here: " .. l); return true end
      end)
    end
  end
  nextStep()
end

-- At the workshop but the prep isn't done: back to the records room and do it from there, once
local function reprep(why)
  if run.reprep then fail("The rig still wants the prep: " .. why); return end
  run.reprep = true
  info("yellow", "The prep isn't done: doing it from the records room")
  walk(TO_RECORDS, function() walk(PREP, rig, 3) end)
end

rig = function()
  run.stage, run.failures = "rig", run.failures or 0
  send("look testcoupler")
  waitFor("the card", 10, function(l)
    if l:find("Three signed test cards certify the coupler", 1, true) then toRusk(); return true end
    if l:find("^'Study containment' in the records room") then reprep(l); return true end
    local n, w, e = C.parseCard(l)
    if not n then return end
    local wn, en = C.notches(w, e)
    if not wn then
      fail(string.format("Card %d (west %d, east %d) doesn't fit %d/%d units per notch", n, w, e, C.per.west, C.per.east))
      return true
    end
    run.card = n
    info("white", string.format("Card %d: west %d units = notch %d, east %d units = notch %d", n, w, wn, e, en))
    send("calibrate west " .. wn)
    send("calibrate east " .. en)
    send("loadtest coupler")
    waitFor("the load test", 15, function(t)
      if t:find("^Both measured loads match card") then rig(); return true end
      if t:find("^The third load card holds") then info("green", "All three cards passed"); walk(TO_RUSK, handIn); return true end
      -- AutoQuest lines, unconfirmed: the cards were signed already
      if t:find("The three load cards are already signed.", 1, true) or t:find("All three load cards have passed.", 1, true) then
        toRusk(); return true
      end
      -- AutoQuest line, unconfirmed: the prep isn't done (or didn't count)
      if t:find("The test setup is not yet complete.", 1, true) then reprep(t); return true end
      if t:find("^The rig reads west") or t:find("^Set both dials deliberately")
        or t:find("The mismatched load is released safely.", 1, true) then
        run.failures = run.failures + 1
        if run.failures > 3 then fail("The load test keeps failing: " .. t); return true end
        info("yellow", "Load test failed, trying again: " .. t)
        setTimer(1, rig)
        return true
      end
    end)
    return true
  end)
end

toRusk = function() info("white", "The coupler's cards are already signed"); walk(TO_RUSK, handIn) end

handIn = function()
  run.stage = "handin"
  send("say coupler")
  waitFor("Rusk's reward", 10, function(l)
    if l:find("^Chief Rusk says, 'Three load records") then
      qualified("Containment assignment done: Rusk pays 500,000 zenni and 40 tokens")
      return true
    end
  end)
end

-- crecall;leave into space, then `then_` (pursue Rusk, or Cumber)
local function travel(then_)
  if C.travel == "" then return then_() end
  run.stage, run.travelThen = "travel", then_
  for c in C.travel:gmatch("[^;]+") do send(c) end
  -- `leave` from the clan hall shows the space room, ending "You can 'land' here."
  -- ("You fly up into the air." first when you weren't flying)
  waitFor("space", 10, function(l)
    if l == "You can 'land' here." then setTimer(1, then_); return true end
  end, then_)
end

function C.start()
  C.stop(true)
  run = { active = true }
  info("green", "Containment assignment: off to Chief Rusk")
  travel(pursue)
end

-- ---------------------------------------------------------------- the Cumber fight
-- `cumber fight`: AutoQuest's ending. Into Cumber's Confinement (south of Restraint Anchor South),
-- `inspect restraints`, open with `challenge`, flee his rush when it's aimed at you, then go back in.
-- Seen in our logs: `pursue cumber` (tracks to Restraint Anchor South or into the Confinement),
-- "The inner containment interlock requires the completed rehearsal.", the rush line, and
-- "Cumber's containment echo is dead!  R.I.P.". The rest are AutoQuest lines, unconfirmed.
C.MIN_PL = 25e9
C.ECHO = "Cumber's containment echo"
local REFUSED = { "The inner containment interlock requires the completed rehearsal.", "Your containment clearance is incomplete." }
local SHUT = "Chief Rusk's interlock stays shut:"

function C.basePl()
  local M = rawget(_G, "MSDP")
  local n = M and M.Player and tonumber(M.Player.BasePl)
  if n then return n end
  local raw = type(rawget(_G, "msdp")) == "table" and msdp.BASE_PL or nil
  return raw and tonumber((tostring(raw):gsub(",", ""))) or nil
end
function C.myName()
  local M = rawget(_G, "MSDP")
  local n = M and M.Player and M.Player.name
  if type(n) == "string" and n ~= "" then return n end
end
-- "Cumber's containment echo fixes his eyes on <name> and lowers his shoulder. His rush will strike
-- that fighter in two rounds!" (the game wraps it after "strike"). True when it's aimed at you;
-- without a name from the MSDP package, any rush counts.
function C.rushAt(l)
  local who = l:match("^Cumber's containment echo fixes his eyes on (%S+) and lowers his shoulder%.")
  if not who then return false end
  local me = C.myName()
  return not me or who:lower() == me:lower()
end

local huntCumber, enterCumber, fightCumber, cumberDead

-- Cumber's down (dead, or already respawning): try again in a minute
local function cumberLater(why)
  run.waits = (run.waits or 0) + 1
  if run.waits > 30 then fail("Waited half an hour for Cumber: " .. why); return end
  info("yellow", why .. ": trying again in a minute")
  setTimer(60, huntCumber)
end

-- the refusals at the Confinement; true when the line was one
local function refused(l)
  for _, r in ipairs(REFUSED) do
    if l == r then
      if run.didQualify then fail("Still not cleared for Cumber after the assignment: " .. l); return true end
      run.didQualify = true
      info("yellow", "Not cleared for Cumber yet: doing Rusk's containment assignment first")
      run.after = huntCumber
      travel(pursue)
      return true
    end
  end
  if l:find(SHUT, 1, true) == 1 then cumberLater("Rusk's interlock stays shut"); return true end
end

huntCumber = function()
  run.stage, run.room = "cumber", nil
  send("pursue cumber")
  waitFor(C.ECHO, 120, function(l)
    if l == "Restraint Anchor South" or l == "Cumber's Confinement" then run.room = l; return end
    if refused(l) then return true end
    if l == "You have successfully tracked down " .. C.ECHO .. "!" or l == "You're already in the same room!!" then
      enterCumber(function() send("inspect restraints")
        waitFor("the restraints", 4, function(t)
          if t:find("The north exit remains your retreat route.", 1, true) then fightCumber(); return true end
        end, fightCumber)
      end)
      return true
    elseif l == "You sense no ki." then cumberLater("Can't sense Cumber"); return true end
  end)
end

-- into the Confinement (unless already there), then `inside()`; refusals come after the room
enterCumber = function(inside)
  run.stage = "cumber"
  local function settle()
    waitFor("the interlock", 2, function(l) return refused(l) end, inside)
  end
  if run.room == "Cumber's Confinement" then return settle() end
  send("south")
  waitFor("Cumber's Confinement", 15, function(l)
    if l == "Cumber's Confinement" then run.room = l; settle(); return true end
    if refused(l) then return true end
    -- the Confinement's only exit is north: no south means we were in there already
    if l == "Alas, you cannot go that way..." then run.room = "Cumber's Confinement"; settle(); return true end
  end)
end

fightCumber = function()
  run.stage, run.fighting, run.cumberOn = "fight", true, true
  info("white", "Challenging " .. C.ECHO)
  send("challenge")
  run.wait, run.handler = C.ECHO .. " to die", nil
  stopTimer()
  if not run.fightTimer then
    run.fightTimer = tempTimer(1800, function() run.fightTimer = nil; if run.active then fail("The Cumber fight took over half an hour") end end)
  end
end

cumberDead = function()
  run.fighting, run.dead = false, true
  if run.fightTimer then killTimer(run.fightTimer); run.fightTimer = nil end
  -- the drops follow the death line
  setTimer(3, function()
    local got = run.trophy
    C.stop(true)
    info("green", "Cumber's containment echo is dead" .. (got and ": you got Cumber's bitten chain link" or ""))
  end)
end

-- flee the rush (the north exit is the retreat), let it pass, then back in and challenge again
local function dodge()
  run.fighting, run.room = false, nil
  info("yellow", "Cumber's rush is aimed at you: fleeing")
  send("flee")
  setTimer(7, function() enterCumber(fightCumber) end)
end

function C.fight()
  C.stop(true)
  local pl = C.basePl()
  if pl and pl < C.MIN_PL then
    info("red", string.format("Cumber needs 25 billion base PL; you have %.1f billion - not going", pl / 1e9))
    return
  end
  run = { active = true }
  if not pl then info("yellow", "Can't read your base PL (needs the MSDP package and a `score`): Cumber needs 25 billion") end
  info("green", "Off to fight " .. C.ECHO)
  travel(huntCumber)
end

-- A rival jumps you: fight back, then start that step again
function C.rival(name)
  if run.rival then return end
  run.rival = { name = name, stage = run.stage }
  stopTimer()
  info("yellow", "Rival: " .. name .. " - fighting back")
  send(C.attack .. " " .. name:match("^(%S+)"):lower())
  run.wait, run.handler = name .. " to die", nil
  setTimer(300, function() fail("The fight with " .. name .. " is taking too long") end)
end

-- ---------------------------------------------------------------- every line
function C.line(l)
  if not run.active or type(l) ~= "string" then return end
  local rival = l:match("^(.-) flies out of nowhere and attacks you!")
  if rival then return C.rival(rival) end
  if run.rival then
    if l == run.rival.name .. " is dead!  R.I.P." or l:find(run.rival.name .. " is dead!", 1, true) == 1 then
      local stage = run.rival.stage
      run.rival = nil
      info("green", "Rival down")
      -- a pursue that was cut off is redone; on the walk the current step is resent
      setTimer(2, function()
        if stage == "pursue" then pursue()
        elseif stage == "cumber" or stage == "fight" then huntCumber()
        elseif stage == "walk" then walk(run.route, run.done, run.step - 1)
        elseif stage == "rig" then rig()
        elseif stage == "handin" then handIn()
        elseif stage == "travel" then travel(run.travelThen or pursue)
        else takeAssignment() end
      end)
    end
    return
  end
  if run.cumberOn or run.dead then
    if l:find("Cumber's bitten chain link", 1, true) then run.trophy = true end
    if run.dead then return end
    if l:find(C.ECHO .. " is dead!", 1, true) == 1 then return cumberDead() end
    if run.fighting and C.rushAt(l) then return dodge() end
  end
  if run.handler and run.handler(l) then return end
end

-- ---------------------------------------------------------------- `cumber` alias
C.HELP = {
  { "cumber start",          "Do Chief Rusk's containment assignment on the Prison Planet, start to finish" },
  { "cumber travel <cmds>",  "Gets you to space before `pursue rusk`, ;-separated (now: " .. (C.travel ~= "" and C.travel or "none") .. "; `off` skips it)" },
  { "cumber attack <cmd>",   "Attack used on rivals (now: " .. C.attack .. ")" },
  { "cumber solve",          "At the workshop rig: just solve the cards" },
  { "cumber fight",          "Fight Cumber's containment echo (25 billion base PL; does the assignment first if Rusk hasn't cleared you)" },
  { "cumber stop",           "Stop" },
  { "cumber update",         "Update Cumber to the latest release" },
}
function C.help()
  cecho("\n<cyan>Cumber's containment assignment (cumber):\n")
  for _, h in ipairs(C.HELP) do cecho(string.format("  <yellow>%-22s<white>%s\n", h[1], h[2])) end
end

function C.command(c, arg)
  if c == "start" or c == "go" then C.start()
  elseif c == "solve" then C.stop(true); run = { active = true }; rig()
  elseif c == "fight" or c == "cumber" then C.fight()
  elseif c == "travel" and arg then
    C.travel = (arg == "off" or arg == "none") and "" or arg
    C.HELP[2][2] = "Gets you to space before `pursue rusk`, ;-separated (now: " .. (C.travel ~= "" and C.travel or "none") .. ")"
    save(); info("white", "Travel: " .. (C.travel ~= "" and C.travel or "none"))
  elseif c == "attack" and arg then C.attack = arg; save(); info("white", "Attack: " .. arg)
  elseif c == "stop" then C.stop()
  else C.help() end
end
