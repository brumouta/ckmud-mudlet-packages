-- SacredKai: the Trial of Resonance. Run from the repo root: lua tests/SacredKai_test.lua
local now, id, timers, inbox, sent = 0, 0, {}, {}, {}
local respond
function send(c) sent[#sent + 1] = c; if respond then respond(c) end end
function cecho(s) LOG = (LOG or "") .. s end
function tempTimer(d, f) id = id + 1; timers[id] = { at = now + d, f = f }; return id end
function killTimer(i) if i then timers[i] = nil end end
local function say(l) inbox[#inbox + 1] = l end
local function pump() while #inbox > 0 do skai.line(table.remove(inbox, 1)) end end
local function run(secs)
  pump()
  for _ = 1, secs * 10 do
    now = now + 0.1
    local due = {}
    for i, t in pairs(timers) do if t.at <= now + 1e-9 then due[#due + 1] = i end end
    table.sort(due)
    for _, i in ipairs(due) do local t = timers[i]; if t then timers[i] = nil; t.f(); pump() end end
  end
end
local function ok(c, what) assert(c, what); print("OK  " .. what) end
dofile("packages/SacredKai/src/SacredKai.lua")

-- hints and crystals as in the game log
local HINTS = {
  ["0,-2"] = "The final key is purest light.",
  ["0,-3"] = "Beyond the middle, golden awaits.",
  ["-1,-3"] = "The first glow comes from jade forests.",
  ["-1,-4"] = "Midway through, amber guides the path.",
  ["0,-4"] = "Near the end, violet energy pulses.",
  ["1,-4"] = "The third step shines azure.",
  ["1,-3"] = "After the first, seek the crimson crystal.",
}
local LOGCRYSTALS = {
  ["0,2"] = "crimson", ["0,3"] = "azure", ["-1,3"] = "violet", ["-1,4"] = "golden",
  ["0,4"] = "jade", ["1,4"] = "light", ["1,3"] = "amber",
}

ok(skai.hintPlace(HINTS["1,-3"]) == 2 and skai.hintPlace(HINTS["-1,-3"]) == 1, "after the first is 2, first is 1")
ok(skai.hintPlace(HINTS["0,-3"]) == 5 and skai.hintPlace(HINTS["-1,-4"]) == 4, "beyond the middle is 5, midway is 4")
ok(skai.hintPlace(HINTS["0,-2"]) == 7 and skai.hintPlace(HINTS["0,-4"]) == 6 and skai.hintPlace(HINTS["1,-4"]) == 3, "final 7, near the end 6, third 3")
ok(table.concat(skai.path("1,0", "0,-2"), "") == "wss", "Guardian to the first spirit: w s s")
ok(table.concat(skai.path("1,-3", "0,2"), "") == "wnnnnn", "last spirit to the crimson crystal")

local STEP = { n = { 0, 1 }, s = { 0, -1 }, e = { 1, 0 }, w = { -1, 0 } }
local here, touched, crystals, harmonyAt
local openAt, noListen = 0, false  -- the barrier lifts at openAt (game: after "Listen carefully!")
local function world(cr)
  here, touched, crystals = "1,0", {}, cr
  respond = function(c)
    if c == "say yes" then
      say("You say, 'yes'")
      say("Guardian of Resonance exclaims, 'Excellent! You have 90 seconds to touch the crystals in the correct sequence!'")
      openAt = now + 2
      if not noListen then
        tempTimer(2, function() say("Guardian of Resonance exclaims, 'The spirit guardians will guide you with their hints. Listen carefully!'") end)
      end
    elseif STEP[c] then
      if here ~= "1,0" and now < openAt then
        say("A mystical barrier blocks your path. The trial must be started first."); say("Alas, you cannot go that way..."); return
      end
      assert((skai.EXITS[here] or ""):find(c), "no exit " .. c .. " from " .. here)
      local x, y = here:match("^(-?%d+),(-?%d+)$")
      here = (tonumber(x) + STEP[c][1]) .. "," .. (tonumber(y) + STEP[c][2])
      say("Trial of Resonance"); say("Status:  Normal"); say("Obvious exits:")
      say("North -  Trial of Resonance")
      if HINTS[here] then
        say("[BOSS] An ethereal spirit floats here, whispering ancient secrets.")
        say("an ethereal spirit says, '" .. HINTS[here] .. "'")
      end
      if crystals[here] then
        say((crystals[here] == "amber" and "An" or "A") .. " glowing " .. crystals[here] .. " crystal pulses with energy here.")
      end
    elseif c == "touch crystal" then
      touched[#touched + 1] = crystals[here]
      say("The " .. crystals[here] .. " crystal hums with power!")
      if table.concat(touched, ",") == "jade,crimson,azure,amber,golden,violet,light" then
        harmonyAt = here
        say("All crystals resonate in harmony! A Fragment of Resonance materializes in your hands!")
      end
    end
  end
end

world(LOGCRYSTALS)
skai.command("start")
run(90)
ok(table.concat(touched, ",") == "jade,crimson,azure,amber,golden,violet,light", "touches the log's order: " .. table.concat(touched, ","))
ok(sent[1] == "say yes", "says yes first")
ok(LOG:find("Fragment of Resonance", 1, true), "says it's done")
local last = sent[#sent]
ok(STEP[last] and skai.EXITS[harmonyAt]:find(last), "one more move after the harmony, to the corridor: " .. last)
local moves = 0
for _, c in ipairs(sent) do if STEP[c] then moves = moves + 1 end end
ok(moves < 45, "inside the time: " .. moves .. " moves")

-- crystals in other places: read, not assumed
sent, LOG = {}, ""
world({ ["0,2"] = "light", ["0,3"] = "jade", ["-1,3"] = "amber", ["-1,4"] = "crimson",
  ["0,4"] = "violet", ["1,4"] = "azure", ["1,3"] = "golden" })
skai.command("start")
run(90)
ok(table.concat(touched, ",") == "jade,crimson,azure,amber,golden,violet,light", "shuffled crystals, same order")

-- his second line never comes: walks after 3 seconds and waits out the barrier
sent, LOG = {}, ""
noListen = true
world(LOGCRYSTALS)
local realYes = respond
respond = function(c) realYes(c); if c == "say yes" then openAt = now + 5 end end
skai.command("start")
run(90)
noListen = false
ok(table.concat(touched, ",") == "jade,crimson,azure,amber,golden,violet,light", "barrier: waits and retries the move")

-- a missing hint is the colour left over
local order = skai.order({ [1] = HINTS["-1,-3"], [2] = HINTS["1,-3"], [3] = HINTS["1,-4"], [4] = HINTS["-1,-4"],
  [5] = HINTS["0,-3"], [6] = HINTS["0,-4"] }, { a = "jade", b = "crimson", c = "azure", d = "amber", e = "golden", f = "violet", g = "light" })
ok(order and order[7] == "light", "six hints: the seventh is the colour left")

-- a touch command the game doesn't know stops it
sent, LOG = {}, ""
world(LOGCRYSTALS)
local base = respond
respond = function(c) if c == "touch crystal" then say("Huh?!?") else base(c) end end
skai.command("start")
run(90)
ok(#touched == 0 and LOG:find("skai touch", 1, true), "a refused touch stops and points at skai touch")

-- the Guardian's question points at the command
LOG = ""
skai.line("Guardian of Resonance asks, 'Are you ready to begin the trial?'")
ok(LOG:find("skai start", 1, true), "the Guardian's question suggests skai start")

-- ---------------------------------------------------------------- Trial of Conviction
local name, dir = skai.relicHint('As you touch the Sacred Sword, whispers echo: "North... the blade points north..."')
ok(name == "Sacred Sword" and dir == "north", "sword hint: north")
name, dir = skai.relicHint('The Ancient Shield hums with power: "The guardian\'s stance is southern..."')
ok(name == "Ancient Shield" and dir == "south", "shield hint: southern")
name, dir = skai.relicHint('The Mystic Orb pulses with energy: "Eastern alignment..."')
ok(name == "Mystic Orb" and dir == "east", "orb hint: eastern")
ok(skai.relicHere("The Divine Crown sits here, radiating holy power.") == "Divine Crown", "sees the crown")

local RELICS = {
  ["Sacred Sword"] = { "rests here, gleaming in the light.", 'As you touch the Sacred Sword, whispers echo: "North... the blade points north..."' },
  ["Mystic Orb"] = { "floats here, swirling with arcane energy.", 'The Mystic Orb pulses with energy: "Eastern alignment..."' },
  ["Ancient Shield"] = { "lies here, covered in mystical runes.", 'The Ancient Shield hums with power: "The guardian\'s stance is southern..."' },
  ["Divine Crown"] = { "sits here, radiating holy power.", 'The Divine Crown glows softly: "Power in the west..."' },
}
local PED = { ["4,6"] = "north", ["4,-6"] = "south", ["7,0"] = "east", ["1,0"] = "west" }
local GOES = { ["Sacred Sword"] = "north", ["Mystic Orb"] = "east", ["Ancient Shield"] = "south", ["Divine Crown"] = "west" }
local floor, held, placed, inv
local function conviction(at, goes)
  if goes then GOES = goes end
  here, floor, held, placed = "0,0", {}, {}, {}
  inv = { "Spirit Sword", "Sword of Darkness" }  -- the player's own swords come first
  for cellk, n in pairs(at) do floor[cellk] = n end
  respond = function(c)
    if c == "say yes" then
      say("You say, 'yes'")
      say("Guardian of Conviction exclaims, 'Excellent! You have 150 seconds to find and arrange the sacred relics on the pedestals!'")
      say("Guardian of Conviction exclaims, 'The relics will whisper their destinations when you touch them. Listen carefully!'")
    elseif STEP[c] then
      assert((skai.CONVICTION[here] or ""):find(c), "no exit " .. c .. " from " .. here)
      local x, y = here:match("^(-?%d+),(-?%d+)$")
      here = (tonumber(x) + STEP[c][1]) .. "," .. (tonumber(y) + STEP[c][2])
      say("Trial of Conviction"); say("Obvious exits:"); say("West  -  Trial of Conviction")
      if PED[here] then say("A stone pedestal stands here, waiting for an offering.") end
      if floor[here] then say("The " .. floor[here] .. " " .. RELICS[floor[here]][1]) end
    elseif c == "get all" and floor[here] then
      local n = floor[here]; floor[here] = nil; held[n] = true
      local hint = RELICS[n][2]
      if n == "Sacred Sword" and GOES[n] == "south" then hint = 'As you touch the Sacred Sword, whispers echo: "South... follow the blade\'s shadow..."' end
      say(hint); say("You get the " .. n .. "."); inv[#inv + 1] = n
    elseif c:match("^locate (%a+)$") then
      local w = c:match("^locate (%a+)$")
      say("Your scouter scans your inventory for '" .. w .. "'...")
      local k = 0
      for _, n in ipairs(inv) do
        if n:lower():find(w, 1, true) then k = k + 1; say("#" .. k .. ". " .. (held[n] and "the " or "") .. n) end
      end
      say("Total items displayed: " .. k)
    elseif c:match("^put ") then
      local idx, w = c:match("^put (%d+)%.(%a+) pedestal$")
      if not idx then w = c:match("^put (%a+) pedestal$"); idx = 1 end
      local k, pick = 0, nil
      for i, n in ipairs(inv) do
        if n:lower():find(w, 1, true) then k = k + 1; if k == tonumber(idx) then pick = i end end
      end
      local n = pick and inv[pick]
      if not (n and held[n] and PED[here] == GOES[n]) then say("The pedestal rejects this offering!"); return end
      table.remove(inv, pick); held[n] = nil; placed[n] = PED[here]
      say("The pedestal glows brightly! This relic resonates perfectly!")
      local left = 0
      for _ in pairs(held) do left = left + 1 end
      for _ in pairs(floor) do left = left + 1 end
      if left == 0 then say("All four relics resonate! Return to the Guardian of Conviction before time runs out.") end
      say("You put the " .. n .. " in a stone pedestal.")
    else
      say("Huh?!?")
    end
  end
end
local START = { ["4,0"] = "Sacred Sword", ["3,-5"] = "Mystic Orb", ["7,2"] = "Ancient Shield", ["7,-2"] = "Divine Crown" }
local function allRight()
  for n, d in pairs(GOES) do if placed[n] ~= d then return false end end
  return true
end

sent, LOG = {}, ""
conviction(START)
skai.line("[BOSS] The Guardian of Conviction is awaiting seekers of the trials here.")
skai.command("start")
run(150)
ok(allRight(), "conviction: each relic on its pedestal")
ok(skai.place == "put {item} pedestal", "places with put")
local usedIndex = false
for _, c in ipairs(sent) do if c:match("^put 3%.sword pedestal$") then usedIndex = true end end
ok(usedIndex, "the Sacred Sword by its locate number (3.sword), not the Spirit Sword")
moves = 0
for _, c in ipairs(sent) do if STEP[c] then moves = moves + 1 end end
ok(moves < 75, "conviction inside the time: " .. moves .. " moves")
ok(LOG:find("All four relics placed", 1, true), "says all four are placed")
ok(here == "0,0", "walks back to the Guardian of Conviction")

-- the log's third run: the Crown is passed on the way to a pedestal and picked up then
local saved, savedGoes = {}, GOES
for n, r in pairs(RELICS) do saved[n] = r[2] end
sent, LOG = {}, ""
conviction({ ["2,1"] = "Mystic Orb", ["3,0"] = "Ancient Shield", ["4,0"] = "Sacred Sword", ["4,-3"] = "Divine Crown" },
  { ["Sacred Sword"] = "west", ["Mystic Orb"] = "south", ["Ancient Shield"] = "north", ["Divine Crown"] = "east" })
RELICS["Mystic Orb"][2] = 'The Mystic Orb pulses with energy: "Southern resonance..."'
RELICS["Ancient Shield"][2] = 'The Ancient Shield hums with power: "The guardian faces north..."'
RELICS["Divine Crown"][2] = 'The Divine Crown glows softly: "Dominion over the east..."'
RELICS["Sacred Sword"][2] = 'As you touch the Sacred Sword, whispers echo: "West... where the sun sets..."'
skai.command("start", "conviction")
run(150)
ok(allRight() and here == "0,0", "third run's layout: all placed, back at the Guardian")
for n, h in pairs(saved) do RELICS[n][2] = h end
GOES = savedGoes

-- a relic somewhere new: looked for
sent, LOG = {}, ""
conviction({ ["4,0"] = "Sacred Sword", ["2,6"] = "Mystic Orb", ["7,2"] = "Ancient Shield", ["7,-2"] = "Divine Crown" })
skai.command("start", "conviction")
run(150)
ok(allRight(), "conviction: a moved relic is found")

-- the log's second run: Sword north of the west crossroads, and it goes south
sent, LOG = {}, ""
conviction({ ["2,1"] = "Sacred Sword", ["3,-5"] = "Mystic Orb", ["7,2"] = "Ancient Shield", ["7,-2"] = "Divine Crown" },
  { ["Sacred Sword"] = "south", ["Mystic Orb"] = "east", ["Ancient Shield"] = "north", ["Divine Crown"] = "west" })
RELICS["Ancient Shield"][2] = 'The Ancient Shield hums with power: "North..."'
skai.command("start", "conviction")
run(150)
ok(allRight(), "conviction: hints differ per run, relic in a new spot")

-- a bad pedestal command left in memory by an older build: back to put, and it still works
sent, LOG = {}, ""
skai.place = "place {item}"
conviction(START, { ["Sacred Sword"] = "north", ["Mystic Orb"] = "east", ["Ancient Shield"] = "south", ["Divine Crown"] = "west" })
RELICS["Ancient Shield"][2] = 'The Ancient Shield hums with power: "The guardian\'s stance is southern..."'
local base2 = respond
respond = function(c) if c:match("^place ") then say("Sorry, can you repeat that?") else base2(c) end end
skai.command("start", "conviction")
run(150)
ok(allRight() and skai.place == "put {item} pedestal", "a refused old command falls back to put")

-- back at Resonance, start picks that trial again
skai.line("Guardian of Resonance says, 'Greetings, seeker. Before you lies the Trial of Resonance.'")
sent = {}
world(LOGCRYSTALS)
skai.command("start")
run(90)
ok(table.concat(touched, ",") == "jade,crimson,azure,amber,golden,violet,light", "resonance again after conviction")
print("all passed")
