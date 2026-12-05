-- moro: the Moro questline. Run from the repo root: lua tests/MoroQuest_test.lua
local now, id, timers, temps, inbox, sent = 0, 0, {}, {}, {}, {}
function getEpoch() return now end
local respond
function send(c) sent[#sent + 1] = c; if respond then respond(c) end end
function cecho(s) LOG = (LOG or "") .. s end
function tempTimer(d, f) id = id + 1; timers[id] = { at = now + d, f = f }; return id end
function killTimer(i) if i then timers[i] = nil end end
function tempTrigger(t, f) id = id + 1; temps[id] = { t = t, f = f }; return id end
local RE = {
  [ [[^\s*(\d+)\. (.+), go \w+]] ] = function(l) local n, a = l:match("^%s*(%d+)%. (.+), go %a+"); if n then return { l, n, a } end end,
  [ [[^.*$]] ] = function(l) return { l } end,
  [ [[^The radar shrieks: (.+) is here]] ] = function(l) local w = l:match("^The radar shrieks: (.+) is here"); if w then return { l, w } end end,
  [ [[^You bottle what is left of the light\. (\d+) of (\d+) vials]] ] = function(l)
    local a, b = l:match("^You bottle what is left of the light%. (%d+) of (%d+) vials"); if a then return { l, a, b } end end,
}
function tempRegexTrigger(p, f) id = id + 1; temps[id] = { re = assert(RE[p], p), f = f }; return id end
function killTrigger(i) if i then temps[i] = nil end end
local function say(l) inbox[#inbox + 1] = l end
local function pump()
  while #inbox > 0 do
    local l = table.remove(inbox, 1)
    line = l
    moro.line(l)
    -- as in Mudlet, a trigger made while this line is being handled sees the line too
    local seen = {}
    while true do
      local ids = {}; for i in pairs(temps) do if not seen[i] then ids[#ids + 1] = i end end
      if #ids == 0 then break end
      table.sort(ids)
      for _, i in ipairs(ids) do
        seen[i] = true
        local t = temps[i]
        if t then
          if t.t and l:find(t.t, 1, true) then matches = { t.t }; t.f()
          elseif t.re then local m = t.re(l); if m then matches = m; t.f() end end
        end
      end
    end
  end
end
local function run(secs)
  pump()
  for _ = 1, secs * 2 do
    now = now + 0.5
    local due = {}
    for i, t in pairs(timers) do if t.at <= now then due[#due + 1] = i end end
    table.sort(due)
    for _, i in ipairs(due) do local t = timers[i]; if t then timers[i] = nil; t.f(); pump() end end
  end
end
local function ok(c, what) assert(c, what); print("OK  " .. what) end
dofile("packages/MoroQuest/src/MoroQuest.lua")
ok(moro.auto == true, "auto is on by default")
moro.auto = false   -- the manual flow first

-- 1. the manifest --------------------------------------------------------------------
ok(moro.decode("Ydqwd", "A", "D") == "Vanta", "A reads as D: Ydqwd is Vanta")
say("Merus says, 'Here is the prisoner manifest and a Patrol rebreather. The breach scrambled the five ")
run(1)
ok(sent[1] == "look prisonmanifest", "Merus hands it over: looks at it")
sent, LOG = {}, ""
say("Prisoner manifest. The broken seal prints the Patrol key: A reads as D. Priority names: Ydqwd, ")
say("Eudnnd, Ulphedfn, Whnwhn, Vdjdqer. 0 of 5 deciphered.")
run(1)
ok(table.concat(moro.names, ",") == "Vanta,Brakka,Rimeback,Tektek,Saganbo", "wrapped manifest: " .. table.concat(moro.names, ","))
ok(LOG:find("Vanta, Brakka, Rimeback, Tektek, Saganbo", 1, true) and #sent == 0, "shown, nothing sent")
moro.names = { "Vess", "Gorrum" }   -- left over from an older run: never sent
moro.command("decipher")
ok(table.concat(sent, "|") == "look prisonmanifest", "moro decipher reads the manifest in hand first")
say("Prisoner manifest. The broken seal prints the Patrol key: A reads as D. Priority names: Ydqwd, ")
say("Eudnnd, Ulphedfn, Whnwhn, Vdjdqer. 0 of 5 deciphered.")
run(1)
ok(table.concat(sent, "|") == "look prisonmanifest|decipher Vanta|decipher Brakka|decipher Rimeback|decipher Tektek|decipher Saganbo",
  "then deciphers those names: " .. table.concat(sent, "|"))
sent = {}
say("Prisoner manifest. The broken seal prints the Patrol key: A reads as D. Priority names: Ydqwd, Eudnnd, Ulphedfn, Whnwhn, Vdjdqer. 0 of 5 deciphered.")
run(12)
ok(#sent == 0, "a later look at the manifest only shows it (auto off)")
ok(moro.decode("Tyllyx", "B", "Z") == "Vannaz", "another key: B reads as Z")
ok(table.concat(moro.parseLeft("... Still to post: Vegeta, Namek, Iceria and Konats."), ",") == "Vegeta,Namek,Iceria,Konats"
   and #moro.parseLeft("Still to post: none.") == 0, "reads what's still to post")

-- 2. the bulletins, in a model of the five legs ----------------------------------------
local PIN = {
  Earth  = "You pin a bulletin to the Earth spaceport's arrivals board. A courier stops, reads it twice and hurries off.",
  Vegeta = "You pin a bulletin beside the Zenkonia departures board. A Saiyan reads it and laughs.",
  Namek  = "You pin a bulletin to the Namek spaceport's notice stone. An elder nods slowly.",
  Iceria = "You pin a bulletin to the frosted board of the Iceria spaceport. It freezes to the board at once.",
  Konats = "You pin a bulletin on the Konats spaceport's gate. A swordsman reads it and loosens his blade.",
}
local ORDER = { "Earth", "Vegeta", "Namek", "Iceria", "Konats" }
local left = { Earth = true, Vegeta = true, Namek = true, Iceria = true, Konats = true }
local walked, planet, area, rivalDone, surveyNo = {}, nil, nil, false, {}
local VORTEX = { ["s,s"] = "Earth", ["s,e,e"] = "Vegeta", ["s,w,w"] = "Namek", ["n,w,w"] = "Iceria", ["n,e,e"] = "Konats" }
local SURVEY = { Space = { "Galactic Federation HeadQuarters", "Planet Earth", "Installation 04", "Planet Vegeta", "Lucky M(*)nkey Casino",
                   "Planet Iceria", "Golia Clan Starship", "Planet Konats", "Planet Namek", "Galactic Patrol Station",
                   "Brigade Anchorage", "Prison Planet", "Withered Planet" },
                 Namek = { "Kami's Lookout", "Guru's Compound" }, Iceria = { "Clifftop Village", "Crystal Grotto", "Iron Maiden Heights", "Frostblight Cavern", "City of Zero Nexus" } }
local path = {}
local function leftText()
  local l = {}
  for _, p in ipairs(ORDER) do if left[p] then l[#l + 1] = p end end
  if #l == 0 then return "none" end
  if #l == 1 then return l[1] end
  return table.concat(l, ", ", 1, #l - 1) .. " and " .. l[#l]
end
respond = function(c)
  if c == "recall" then path = {}; planet = nil
  elseif c == "crecall" then path = {}; planet = nil; say("Galactic Federation HeadQuarters")
  elseif c == "leave" then planet = "Space"
  elseif c == "press button" then say("A Grand Atrium")
  elseif c == "enter vortex" then planet = VORTEX[table.concat(path, ",")]; assert(planet, "no vortex at " .. table.concat(path, ",")); say("You step through the portal.")
  elseif c == "n" or c == "s" or c == "e" or c == "w" then
    path[#path + 1] = c
    if planet == "Station" and table.concat(path, ",") == "n,n,w" then
      say("Communications Deck")
      say("The projector pad flickers and a small figure in a Patrol uniform appears, recorded: Jaco of the Galactic Patrol, Earth station.")
      say("The recording ends with coordinates: the Prison Planet, landmark 12 on the Space Map survey.")
    end
  elseif c == "survey" then
    say("Nearby Locations:")
    for i, a in ipairs(SURVEY[planet]) do
      say(i == 1 and planet == "Space" and (" 1. " .. a .. " (you are here)") or string.format("%2d. %s, go East", i, a))
    end
    say("Use the 'survey <area number> fly' to navigate a specific area.")
  elseif c:match("^survey (%d+) fly$") then
    local n = tonumber(c:match("^survey (%d+) fly$")); area = SURVEY[planet][n]
    say("- " .. area .. ", go North.")
    say(planet == "Space" and ("You have arrived at " .. area .. ".") or ("You land on the ground in front of " .. area .. "."))
  elseif c == "enter" and planet == "Space" then planet = "Station"; path = {}; say("Patrol Station Hangar")
  elseif c == "enter" then say(area == "Guru's Compound" and "Guru's Compound - Entrance" or "Zero Nexus - City Gates")
  elseif c:match("^pursue ") then
    say("You begin tracking someone's ki...")
    if planet == "Namek" and not rivalDone then
      say("Transform the Changeling flies out of nowhere and attacks you!")
      say("Transform the Changeling exclaims, 'You won't stand a chance, Vorricer!'")
    else say("You have successfully tracked down " .. c:sub(8) .. "!") end
  elseif c == "de transform" then rivalDone = true; say("Transform the Changeling is dead!  R.I.P.")
  elseif c == "post bulletin" then
    walked[#walked + 1] = planet .. ":" .. table.concat(path, "")
    left[planet] = nil
    if planet == "Iceria" then say(PIN[planet]); say("Still to post: " .. leftText() .. ".")   -- wrapped
    else say(PIN[planet] .. " Still to post: " .. leftText() .. ".") end
    if leftText() == "none" then say("That is all five. Your Patrol band chirps: a recorded transmission waits for you on the Station's comms deck.") end
  end
end
sent, LOG = {}, ""
moro.command("bulletins")
run(60)
ok(next(left) == nil, "all five posted")
ok(table.concat(walked, " ") == "Earth:ssws Vegeta:see Namek:sww Iceria:nwwnnnw Konats:nees", "each walked its own way: " .. table.concat(walked, " "))
local s = table.concat(sent, "|")
ok(s:find("survey 2 fly", 1, true) and s:find("survey 5 fly", 1, true), "survey numbers read from the list")
ok(s:find("de transform|pursue guide", 1, true), "rival: fought, then the pursue again")
ok(LOG:find("All five bulletins posted", 1, true), "says what's next")
ok(s:find("crecall|leave|survey|survey 10 fly|enter|n|n|w", 1, true), "then on to the comms deck: " .. s:sub(-50))
ok(moro.landmark == 12 and LOG:find("Prison Planet, landmark 12", 1, true), "transmission played: Prison Planet, landmark 12")
ok(next(temps) == nil and next(timers) == nil, "nothing left running")
-- only what's still to post, and a single planet
left = { Namek = true, Konats = true }; walked, sent = {}, {}
moro.left = { "Namek", "Konats" }
moro.command("bulletins")
run(60)
ok(table.concat(walked, " ") == "Namek:sww Konats:nees", "picks up from 'Still to post': " .. table.concat(walked, " "))
left = { Vegeta = true, Iceria = true }; walked = {}
moro.command("post", "vegeta")
run(30)
ok(table.concat(walked, " ") == "Vegeta:see" and left.Iceria, "moro post vegeta: just that one")
-- a step that never answers: stops with a message
respond = function() end
LOG = ""; moro.command("bulletins", "earth"); run(60)
ok(LOG:find("Timed out", 1, true) and next(temps) == nil and next(timers) == nil, "a stuck step times out and cleans up")
moro.command("comms"); moro.command("stop")
ok(next(temps) == nil and next(timers) == nil, "moro stop cleans up the comms run")
moro.command("bulletins", "earth"); moro.command("stop")
ok(next(temps) == nil and next(timers) == nil, "moro stop cleans up")
print("\nmoro: ALL PASSED")

-- the automatic chain ---------------------------------------------------------------
moro.stop(); moro.auto = true
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
respond = nil
sent = {}
say("the Galactic King says, 'The Galactic Patrol needs every officer it has. Something broke out of our deepest prison. Say 'breakout' if you will help.'")
run(1)
ok(sent[1] == "say breakout", "the King asks: says breakout")
say("the Galactic King says, 'The Galactic Patrol needs every officer it has. Something broke out of our deepest prison. Say 'breakout' if you will help.'")
run(1)
ok(#sent == 1, "only once if he repeats it")
say("the Galactic King says, 'Ten million years that cell held, and now it is empty, along with half the prison. Agent Merus has the manifest; his office is up the stair from the concourse.")
run(1)
ok(sent[2] == "pursue merus", "goes to Merus")
sent = {}
say("Merus says, 'Here is the prisoner manifest and a Patrol rebreather. The breach scrambled the five priority names.'")
say("Prisoner manifest. The broken seal prints the Patrol key: A reads as X. Priority names: Sxkqx, Dloorj, Sbpp, Qbhqbh, Pxdxkyl. 0 of 5 deciphered.")
run(1)
ok(table.concat(sent, "|") == "look prisonmanifest|decipher Vanta|decipher Gorrum|decipher Vess|decipher Tektek|decipher Saganbo", "looks and deciphers: " .. table.concat(sent, "|"))
sent = {}
say("Saganbo. All five names: report to Merus. Walk into his office with the manifest; he will take your report.")
run(1)
ok(sent[1] == "pursue merus", "reports: pursues Merus")
say("You're already in the same room!!")
run(1)
ok(table.concat(sent, "|") == "pursue merus|s|n", "already there: steps out and back in")
sent = {}
say("Merus says, 'Five names. Four of them we can find. Here are the wanted bulletins: 'post bulletins' at the spaceports of Earth, Vegeta, Namek, Iceria and Konats.'")
run(2)
ok(table.concat(sent, "|"):find("^recall|press button|s|s|enter vortex"), "starts the bulletins: " .. table.concat(sent, "|"))
moro.stop()

-- auto off: only hints
moro.auto = false; sent = {}; LOG = ""
say("Saganbo. All five names: report to Merus. Walk into his office with the manifest; he will take your report.")
say("Merus says, 'Five names. Four of them we can find. Here are the wanted bulletins: 'post bulletins' at the spaceports.'")
run(2)
ok(#sent == 0 and LOG:find("moro stage bulletins", 1, true), "auto off: nothing sent, shows the command")

-- 4. the Power Core -------------------------------------------------------------------
local fits = moro.solve("Green is never last. Green goes last unless red goes first. Gold sits beside red.", { "gold", "green", "blue", "red" })
ok(#fits == 1 and table.concat(fits[1], ",") == "red,gold,green,blue", "the plaque from the log: red, gold, green, blue")
local f2, unk = moro.solve("Blue goes first. Red comes after gold. Gold is not next to blue. Something odd here.", { "gold", "green", "blue", "red" })
ok(#unk == 1 and #f2 == 1 and table.concat(f2[1], ",") == "blue,green,gold,red", "before/after, not next to, an unknown clue: " .. (f2[1] and table.concat(f2[1], ",") or "none"))
ok(#moro.solve("Red is last. Red goes first.", { "gold", "green", "blue", "red" }) == 0, "clues that can't all hold: no order")

-- the trip, walk and plaque, with a rival on the way
moro.stop(); moro.auto = true
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent = {}
local rooms = { ["Landing Pad"] = {} }
local here = "Landing Pad"
local rivalOnce = true
respond = function(c)
  if c == "survey" then say("12. Prison Planet, go East")
  elseif c == "survey 12 fly" then say("You have arrived at Prison Planet.")
  elseif c == "land" then say("Landing Pad"); say("A prison landing droid checks the departure lane.")
  elseif c == "look" then say(here)
  elseif c == "look plaque" then
    say("Breaker order for today: Green is never last. Green goes last unless red goes first. Gold sits beside red.")
    say("")
  elseif c:match("^de ") then say("Rax the Saiyan is dead!  R.I.P.")
  else
    for _, r in ipairs(moro.TO_CORE) do
      if r[1] == c and not rooms[r[2]] then
        rooms[r[2]] = true; here = r[2]
        say(here)
        if here == "Gatehouse" and rivalOnce then rivalOnce = false; say("Rax the Saiyan flies out of nowhere and attacks you!") end
        if here == "Power Core" then
          for _, col in ipairs({ "gold", "green", "blue", "red" }) do say("The " .. col .. " breaker stands by the core.") end
          say("A brass plaque is bolted beside the breakers.")
        end
        return
      end
    end
  end
end
moro.prison()
run(30)
local all = table.concat(sent, "|")
ok(all:find("^crecall|leave|survey|survey 12 fly|land|n|"), "flies there and lands: " .. all:sub(1, 60))
ok(all:find("de rax", 1, true) and all:find("de rax|look|n", 1, true), "a rival on the way: fights, looks, walks on")
ok(all:find("w|d|n|n|look plaque|reroute red|reroute gold|reroute green|reroute blue$"), "walks to the core and reroutes: " .. all:sub(-90))
local moves = 0
for _, c in ipairs(sent) do if c == "n" or c == "e" or c == "w" or c == "d" then moves = moves + 1 end end
ok(moves == #moro.TO_CORE, "no extra moves (" .. moves .. ")")
respond = nil

-- more clue wordings, each checked on its own against red, gold, green, blue (1..4)
local C = { "red", "gold", "green", "blue" }
local isC = { red = true, gold = true, green = true, blue = true }
local POS = { red = 1, gold = 2, green = 3, blue = 4 }
local cases = {
  { "Red and gold are side by side", true }, { "Red and green are side by side", false },
  { "Gold and blue are not next to each other", true }, { "Green and blue are adjacent", true },
  { "Blue is somewhere before red", false }, { "Blue is somewhere after red", true },
  { "Gold comes right after red", true }, { "Green comes directly after red", false },
  { "Gold is immediately before green", true },
  { "Gold is neither first nor last", true }, { "Red is neither first nor last", false },
  { "Blue is first or last", true }, { "Green is either first or last", false },
  { "Red is at one end", true }, { "Green sits at either end", false },
  { "One breaker sits between red and green", true }, { "Exactly one breaker sits between red and blue", false },
  { "There are two breakers between red and blue", true }, { "No breaker sits between gold and green", true },
  { "The green breaker doesn't go first", true }, { "Gold isn't last", true }, { "Blue isn't last", false },
  { "Green is third", true }, { "Red goes 1st", true }, { "Blue is later than gold", true },
  { "Green goes last unless red goes first", true }, { "Red goes first if green goes last", true },
}
for _, c in ipairs(cases) do
  local f = moro.clue(c[1], isC)
  ok(f and f(POS, 4) == c[2], "clue: " .. c[1] .. " -> " .. tostring(c[2]))
end
ok(moro.clue("Silver sits beside red", isC) == nil, "a clue about a color that isn't there isn't guessed at")
ok(moro.clue("The core hums quietly", isC) == nil, "a sentence that isn't a clue is left alone")


-- 5. the riots ------------------------------------------------------------------------
moro.stop(); moro.auto = true
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
local LEADERS = { ["Cell Block B, Exercise Pen"] = { "Sister Voll", "Sister Voll" },
                  ["Cell Block D, Nest"] = { "Pyke", "Pyke" },
                  ["Cell Block C, Chapel"] = { "Krugg", "Krugg the Chainbreaker" } }
local here, killed, fighting = "Power Core", 0, nil
local exits = {}
for _, leg in ipairs(moro.RIOT_LEGS) do
  if leg.walk then
    local prev = leg.from
    for _, r in ipairs(leg.walk) do exits[prev .. "|" .. r[1]] = r[2]; prev = r[2] end
  end
end
respond = function(c)
  if c == "look" then return say(here) end
  if fighting and c:match("^de ") then
    local who = fighting; fighting = nil; killed = killed + 1
    if killed < 3 then say(who[1] .. " goes down. " .. killed .. " of 3 blocks quiet.")
    else say("The last riot leader goes down and the cell blocks fall silent. Warden Irico is upstairs in Administration.") end
    say(who[2] .. " is dead!  R.I.P.")
    return
  end
  if fighting then return say("No way!  You're fighting for your life!") end
  local to = exits[here .. "|" .. c]
  if to then
    here = to; say(here)
    local l = LEADERS[here]
    if l and not l.done then
      l.done = true; fighting = l
      say(l[1] .. " steps out of the dark at the end of the block, and the riot here has a leader.")
    end
  end
end
moro.line("The core roars back to full strength. Every light in the cell blocks comes on at once, and three voices start shouting from blocks B, C and D.")
run(60)
local all = table.concat(sent, "|")
ok(LOG:find("riots in blocks B, C and D", 1, true), "the core comes back: off to the riots")
ok(all:find("de voll", 1, true) and all:find("de pyke", 1, true) and all:find("de krugg", 1, true), "fights all three leaders: " .. all:sub(1, 80))
ok(killed == 3 and here == "Administrative Stair", "ends on the Administrative Stair (" .. here .. ")")
ok(LOG:find("Cell blocks quiet", 1, true), "says the blocks are quiet")

-- 6. the vault, the sealstone and back to Merus (chained after the riots)
for _, leg in ipairs(moro.VAULT_LEGS) do
  if leg.walk then
    local prev = leg.from
    for _, r in ipairs(leg.walk) do exits[prev .. "|" .. r[1]] = r[2]; prev = r[2] end
  end
end
exits["Patrol Station Hangar|n"] = "Docking Ring"; exits["Docking Ring|n"] = "Patrol Concourse"
exits["Patrol Concourse|u"] = "Merus's Office"
local riotRespond = respond
respond = function(c)
  if c == "get sealstone" then return say("You lift the sealstone from the ancient seal. It is cold, and split clean down the middle. Merus will want to see it.") end
  if c == "pursue merus" then
    here = "Merus's Office"
    say("Merus says, 'A Kai seal, ten million years old, split down the middle. Whatever was in that vault is loose.'")
    say(here); return say("You have successfully tracked down Merus!")
  end
  return riotRespond(c)
end
moro.stop(); here = "Administrative Stair"
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
moro.vault()
run(60)
all = table.concat(sent, "|")
ok(all:find("look|n|n|n|n|e|e|n|n|w|w|d|d|get sealstone|pursue merus", 1, true), "Warden, vault, sealstone, Merus: " .. all)
ok(here == "Merus's Office" and LOG:find("Merus has the sealstone", 1, true), "hands it to Merus")
respond = nil

-- 7. the vials: Merus's reminder sends us through the vortexes; each world's grey patch is found
-- by the drain trace (grid distance, the needle within 5), with a rival and a wall on the way
moro.stop()
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
local PATCH = { Vegeta = { 23, -9 }, Iceria = { -14, 6 }, Konats = { 0, 0 } }
local world, x, y, vials, escapee, rivalAt, readings = nil, 0, 0, 1, nil, 4, 0
local fightingRival = false
local D = { n = { 0, -1 }, s = { 0, 1 }, e = { 1, 0 }, w = { -1, 0 } }
local function dist() local t = PATCH[world]; return math.abs(t[1] - x) + math.abs(t[2] - y), t end
respond = function(c)
  if c == "enter vortex" then
    world = ({ ["s|e|e"] = "Vegeta", ["n|w|w"] = "Iceria", ["n|e|e"] = "Konats" })[table.concat(sent, "|", #sent - 3, #sent - 1)]
    x, y = 0, 0; escapee = nil
    return say("You step through the portal.")
  end
  if not world then return end
  if fightingRival then
    if c == "de vexith" then fightingRival = false; return say("Vexith the Demon is dead!  R.I.P.") end
    if c == "calibrate" then return say("Drain trace: 99 squares.") end
    return say("No way!  You're fighting for your life!")
  end
  if D[c] then
    local nx, ny = x + D[c][1], y + D[c][2]
    if world == "Vegeta" and nx == 5 and ny == 0 then return say("Alas, you cannot go that way...") end
    x, y = nx, ny
    return say("a desolate desert")
  end
  if c == "calibrate" then
    readings = readings + 1
    if readings == rivalAt then
      fightingRival = true
      return say("The sky splits open as Vexith the Demon crashes down upon you, wreathed in a blazing aura!")
    end
    local d, t = dist()
    if escapee == "dead" then vials = vials + 1; escapee = "bottled"
      if vials == 4 then return say("You bottle what is left of the light. All four vials are full: take them to Merus.") end
      return say("You bottle what is left of the light. " .. vials .. " of 4 vials.") end
    if d == 0 then escapee = "up"; return say("Drain trace: zero. The ground here is grey and cold. Gorrum rises out of the grey patch!") end
    local needle = ""
    if d <= 5 then
      local ns = (t[2] > y and "south") or (t[2] < y and "north") or ""
      local ew = (t[1] > x and "east") or (t[1] < x and "west") or ""
      needle = " The needle swings " .. (ns .. " " .. ew):gsub("^ ", ""):gsub(" $", "") .. "."
    end
    return say("Drain trace: " .. d .. " square" .. (d == 1 and "" or "s") .. "." .. needle)
  end
  if c == "de gorrum" and escapee == "up" then escapee = "dead"
    say("The escapee collapses into grey dust. Use 'calibrate' here again to fill a vial.")
    return say("Gorrum the Gravity Crusher is dead!  R.I.P.")
  end
  if c == "leave" then world = "space"; return say("You fly up into the air.") end
  if c == "pursue merus" then
    if world ~= "space" then return say("You can't seem to sense Merus's ki from here.") end
    world = nil
    say("Merus says, 'This energy did not stay where it was eaten. Someone is bottling it and moving it. Prisons do not run on their own. Here are 1,000,000,000 zenni and 10,000 tokens.'")
    return say("You have successfully tracked down Merus!")
  end
end
moro.line("Merus says, '1 of 4 vials. Still to bottle: Vegeta, Iceria and Konats. Use 'calibrate' on each world's surface map, defeat the escapee, then 'calibrate' again at the scar. The Trunks and Bulla ships stop at every spaceport. Lost the spectrometer or the case? Say 'lost'.'")
run(2000)
all = table.concat(sent, "|")
ok(all:find("recall|press button|s|e|e|enter vortex|calibrate", 1, true), "off to Vegeta through the vortex")
ok(all:find("de vexith", 1, true), "fights the rival on the way, then carries on")
ok(vials == 4, "bottles Vegeta, Iceria and Konats (" .. vials .. " of 4, " .. readings .. " readings)")
ok(readings <= 30, "several squares per reading, not one: " .. readings .. " readings for 32 + 20 + 0 squares")
ok(all:find("crecall|leave|pursue merus", 1, true) and LOG:find("All vials bottled", 1, true), "then out to space and back to Merus")
ok(LOG:find("Merus has the four vials", 1, true), "hands them in")
sent = {}
moro.line("Merus says, 'The light is being bottled and shipped somewhere. Say 'ready' and I will show you what the Patrol stole back.'")
moro.line("Merus says, 'The light is being bottled and shipped somewhere. Say 'ready' and I will show you what the Patrol stole back.'")
ok(table.concat(sent, "|") == "say ready", "says ready to Merus, once")
local q = moro.needle("south east"); ok(q[1] == "s" and q[2] == "e", "needle: south east")
respond = nil

-- 8. the waybill: walk the holds north from the Docking Collar, find the odd crate
moro.stop()
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
local BILL = { { "114", 40, "dried starlight" }, { "227", 65, "ration bricks" }, { "305", 12, "Patrol uniforms" },
  { "418", 90, "ki batteries" }, { "562", 25, "engine coils" }, { "639", 50, "grey ore" },
  { "771", 33, "medical gel" }, { "846", 87, "sealed energy jars" } }
local room = "Macareni Docking Collar"
local rooms = { "Macareni Docking Collar" }
for _, r in ipairs(moro.HOLDS) do rooms[#rooms + 1] = r[2] end
local at = 1
local wroom
local merusVisits = 0
respond = function(c)
  if c == "look waybill" then
    say("Stolen waybill, eight crates for the Macareni freighter. Compare each line with 'look crates' in the holds; 'tally <number>' records your conclusion:")
    for _, b in ipairs(BILL) do say("Crate " .. b[1] .. ", " .. b[2] .. " units, " .. b[3] .. ".") end
    return say("")
  end
  if c == "unmask penna" then return say("Penna's face slides like wet paint. Seven-Three sits where he sat, pale and smiling. Recording, he says, and touches the back of your neck. Then he is gone. Boss Macareni is on the bridge, north of the galley.") end
  if c == "n" and at == #rooms + 1 then at = at + 1; say("Macareni Bridge")
    return say("Boss Macareni heaves himself out of the captain's chair. Nobody takes from the Macareni gang.") end
  if c == "de macareni" then
    say("Macareni drops a humming ward cell into your hands as he falls. Warden Irico will want it.")
    return say("Boss Macareni is dead!  R.I.P.")
  end
  if c == "pursue merus" then
    merusVisits = merusVisits + 1
    if merusVisits == 1 then
      say("Merus says, 'Warden Irico needs that ward cell. Find his office upstairs in Administration, beyond the Duty Clerk's Counter and Administrative Stair.'")
    else
      say("Merus says, 'Saganbo's crew filed a flight plan for Namek. Prisoners do not file flight plans. Here are 1,000,000,000 zenni and 10,000 tokens.'")
    end
    say("Merus's Office"); return say("You have successfully tracked down Merus!")
  end
  if c == "pursue irico" then
    say("Warden Irico says, 'My ward cell! The grid will hold now.'")
    say("Irico reads the restored log aloud: Saganbo's crew filed a flight plan for Namek. Take that to Merus.")
    say("Warden's Office"); return say("You have successfully tracked down Warden Irico!")
  end
  if c == "survey" then return say(" 7. Prison Planet, go North") end
  if c == "survey 7 fly" then return say("You have arrived at Prison Planet.") end
  if c == "land" then wroom = 0; return say("Landing Pad") end
  if wroom and moro.TO_WARDEN[wroom + 1] and c == moro.TO_WARDEN[wroom + 1][1] then
    wroom = wroom + 1; return say(moro.TO_WARDEN[wroom][2])
  end
  if c == "tally 846" then return say("Crate 846 does not match the hold. You circle it on the waybill. Question the crew in the galley north of the hold with 'interrogate <name>'. Compare the replies before using 'unmask <name>'.") end
  if c == "n" and at == #rooms then
    at = at + 1; say("Macareni Galley")
    for _, n in ipairs({ "Linguin", "Orzo", "Penna", "Fusill", "Rigatto" }) do say(n .. " looks up. To question them, use 'interrogate " .. n:lower() .. "'.") end
    return
  end
  local ANS = { linguin = "I was born on this freighter.", orzo = "Three contracts and one mutiny.",
    penna = "Three contracts and one mutiny.", fusill = "Since Tuesday. Is it still Tuesday?",
    rigatto = "Six years, since the Kanassa run." }
  local q = c:match("^interrogate (%a+)$")
  if q then
    if q == "linguin" then say("A Patrol notice is taped to the galley wall: Seven-Three copies what he has just heard.") end
    local N = q:sub(1, 1):upper() .. q:sub(2)
    say("You ask " .. N .. ": How long have you sailed with this crew?")
    return say(N .. " answers: " .. ANS[q])
  end
  if c == "crecall" then at = 0; return say("Galactic Federation HeadQuarters") end
  if c == "leave" then return say("You fly up into the air.") end
  if c == "survey 11 fly" then return say("You have arrived at Brigade Anchorage.") end
  if c == "enter" then at = 1; return say("Macareni Docking Collar") end
  if c == "n" and at < #rooms then at = at + 1; return say(rooms[at]) end
  if c == "look crates" then
    local b = BILL[at - 1]
    local u = b[1] == "846" and 78 or b[2]
    return say("Crate " .. b[1] .. ", " .. u .. " units, " .. b[3] .. ". Its seal is intact.")
  end
end
moro.line("Merus says, 'The Patrol lifted this waybill off a Macareni gang courier. Their freighter is at the Brigade Anchorage, landmark 11 on the survey.'")
run(60)
all = table.concat(sent, "|")
ok(all:find("crecall|leave|survey 11 fly|enter|look waybill|n|look crates|n|look crates", 1, true), "reads the waybill, then each hold's crate: " .. all:sub(1, 60))
ok(all:find("look crates|tally 846|n|interrogate linguin|interrogate orzo|interrogate penna|interrogate fusill|interrogate rigatto", 1, true), "tallies crate 846, then questions the crew in the galley")
ok(LOG:find("Rigatto: <white>Six years", 1, true), "shows what they said")
ok(all:find("interrogate rigatto|unmask penna", 1, true), "unmasks Penna, who repeated Orzo's answer")
ok(all:find("unmask penna|n", 1, true) and LOG:find("On the Macareni Bridge", 1, true), "then north to the bridge")
ok(all:find("de macareni", 1, true) and all:find("pursue merus", 1, true), "kills Boss Macareni, takes the ward cell to Merus")
ok(all:find("pursue merus|pursue irico|pursue merus", 1, true) and LOG:find("Merus has Irico's log", 1, true), "then pursues Irico with the cell and takes his log back to Merus: " .. all)
ok(LOG:find("Waybill line 8, crate 846: waybill 87 units, hold 78", 1, true), "finds crate 846: 87 on the waybill, 78 in the hold")
respond = nil

-- moro stages / moro stage
moro.stop(); LOG, sent = "", {}
moro.command("stages")
ok(LOG:find("interrogate", 1, true) and LOG:find("manifest", 1, true), "moro stages lists them")
local got
local old = moro.vials
moro.vials = function(a) got = a end
moro.command("stage", "vials Iceria")
ok(got == "Iceria", "moro stage vials Iceria runs that stage with its argument")
moro.vials = old
LOG = ""
moro.command("stage", "nope")
ok(LOG:find("No stage 'nope'", 1, true), "an unknown stage says so")

-- 10. the dragon balls: Namek, Oriz, the radar hunt (two lieutenants), back to Oriz, then Merus
moro.stop()
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
local SPOTS = { { 11, 5 }, { -9, 3 }, { 4, -14 }, { 20, 20 }, { -6, -6 } }
local LIEUT = { { 7, 9, "Yuzun" }, { -15, 2, "Shimorekka" } }
local bx, by, got, place, fightingL = 0, 0, 0, nil, nil
local DIRS = { n = { 0, -1 }, s = { 0, 1 }, e = { 1, 0 }, w = { -1, 0 } }
respond = function(c)
  if c == "enter vortex" then place = "namek"; return say("You step through the portal.") end
  if c == "survey" then return say(" 5. Moori's Village, go North") end
  if c == "survey 5 fly" then place = "village"; return say("You land on the ground in front of Moori's Village.") end
  if c == "e" and place == "village" then place = "door"; return say("a grassy field") end
  if c == "enter" and place == "door" then place = "shrine"; return say("Dragon Clan Shrine Door") end
  if c == "n" and place == "shrine" then
    place = "hall"; say("Dragon Clan Basin Hall")
    if got == 7 then return say("Oriz lays the seven in the basin's hollows and they turn grey. He breaks a chip from the basin's rim and hands it to you: a piece of the dragon stone for the Patrol.") end
    return say("Oriz says, 'The Patrol sends you, and the Brigade sends thieves.'")
  end
  if c == "s" and place == "hall" then place = "shrine"; return say("Dragon Clan Shrine Door") end
  if c == "leave" and place == "shrine" then place = "surface"; bx, by = 0, 0; return say("a grassy field") end
  if c == "leave" and place == "hq" then place = "space"; return say("You fly up into the air.") end
  if c == "crecall" then place = "hq"; return say("Galactic Federation HeadQuarters") end
  if c == "pursue merus" and place == "space" then
    place = "merus"; say("Merus says, 'A chip of the dragon stone. Without a wish they will try something worse, and we will be 'ready'. Here are 1,000,000,000 zenni and 10,000 tokens.'"); return say("You have successfully tracked down Merus!")
  end
  if place ~= "surface" then return end
  if DIRS[c] then bx, by = bx + DIRS[c][1], by + DIRS[c][2]; return say("a grassy field") end
  if fightingL and c:match("^de ") then
    fightingL.done = true; fightingL = nil; got = got + 1
    say("The lieutenant falls. You recover the six star shrine ball.")
    if got == 7 then say("That is all seven: take them to Oriz in the basin hall.") end
    return
  end
  if c == "radar" then
    for _, b in ipairs(SPOTS) do
      if not b.done and b[1] == bx and b[2] == by then
        b.done = true; got = got + 1
        return say("The radar chimes. You lift the three star shrine ball from where it lay. " .. got .. " of 7.")
      end
    end
    for _, l in ipairs(LIEUT) do
      if not l.done and l[1] == bx and l[2] == by then fightingL = l; return say("The radar shrieks: " .. l[3] .. " is here, and the ball goes with them.") end
    end
    if got == 7 then return say("That is all seven: take them to Oriz in the basin hall.") end
    local best, bd
    for _, b in ipairs(SPOTS) do if not b.done then local d = math.abs(b[1] - bx) + math.abs(b[2] - by); if not bd or d < bd then best, bd = b, d end end end
    for _, b in ipairs(LIEUT) do if not b.done then local d = math.abs(b[1] - bx) + math.abs(b[2] - by); if not bd or d < bd then best, bd = b, d end end end
    local ns = (best[2] > by and "south") or (best[2] < by and "north") or ""
    local ew = (best[1] > bx and "east") or (best[1] < bx and "west") or ""
    return say("Nearest signal: " .. bd .. " square" .. (bd == 1 and "" or "s") .. ", " .. (ns .. " " .. ew):gsub("^ ", ""):gsub(" $", "") .. ".")
  end
end
moro.line("Merus says, 'Take this dragon radar. The dragon clan keeps a shrine beside Moori's village: 'enter shrine' east of the village and speak with its keeper.'")
run(1500)
all = table.concat(sent, "|")
ok(all:find("s|w|w|enter vortex|survey|survey 5 fly|e|enter|n|s|leave|radar", 1, true), "Namek, the shrine, Oriz, then out to the radar: " .. all:sub(1, 90))
ok(all:find("de yuzun", 1, true) and all:find("de shimorekka", 1, true), "kills both lieutenants")
ok(got == 7, "all seven balls (" .. got .. ")")
ok(all:find("crecall|leave|pursue merus|say ready", 1, true) and place == "merus", "back to Oriz, then the dragon stone to Merus, say ready")
respond = nil

-- 11. the Brigade ship: airlock code, coils low/middle/high (shuffled), guards, Majora, Saganbo
moro.stop()
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
local G = {}
local function link(a, d, b, back) G[a .. "|" .. d] = b; G[b .. "|" .. back] = a end
link("Macareni Docking Collar", "e", "Macareni Coupling Chamber", "w")
link("Macareni Coupling Chamber", "e", "Enclosed Boarding Tube", "w")
link("Enclosed Boarding Tube", "e", "Boarding Tube Pressure Joint", "w")
link("Boarding Tube Pressure Joint", "e", "Brigade Coupling Chamber", "w")
link("Brigade Coupling Chamber", "e", "Brigade Airlock", "w")
link("Brigade Airlock", "e", "Boarding Passage", "w")
link("Boarding Passage", "n", "Port Guard Walk", "s")
link("Port Guard Walk", "n", "Port Coil Chamber", "s")
link("Boarding Passage", "s", "Starboard Guard Walk", "n")
link("Starboard Guard Walk", "s", "Starboard Coil Chamber", "n")
link("Boarding Passage", "e", "Drive Gallery", "w")
link("Drive Gallery", "u", "Crown Coil Chamber", "d")
link("Drive Gallery", "e", "Aft Passage", "w")
link("Aft Passage", "n", "Brigade Mess Hall", "s")
link("Brigade Mess Hall", "e", "Saganbo's Bridge", "w")
local HUM = { ["Port Coil Chamber"] = { "port", "high, like a taut wire" }, ["Starboard Coil Chamber"] = { "starboard", "in the middle, like a steady voice" },
              ["Crown Coil Chamber"] = { "crown", "low, like a held breath" } }
local spot, hatch, guardUp, guardsDone, shunted, boss = "space", false, nil, {}, {}, nil
respond = function(c)
  if c == "crecall" then spot = "hq"; return say("Galactic Federation HeadQuarters") end
  if c == "leave" then return say("You fly up into the air.") end
  if c == "survey 11 fly" then return say("You have arrived at Brigade Anchorage.") end
  if c == "enter" then spot = "Macareni Docking Collar"; return say(spot) end
  if c == "look waybill" then return say("Your tally names crate 846; it opens the Brigade's airlock.") end
  if c == "hail 846" then hatch = true; return say("The inner hatch opens for ten minutes. Your group may follow you east.") end
  if c == "look" then return say(spot) end
  if guardUp then
    if c == "de guard" then guardsDone[guardUp] = true; guardUp = nil
      say("The corridor guard falls. This watch is clear."); return say("a Brigade corridor guard is dead!  R.I.P.") end
    return say("No way!  You're fighting for your life!")
  end
  if boss and c == "de " .. boss:lower() then local b = boss; boss = nil
    if b == "Saganbo" then say("You receive the Brigade star chart."); return say("Saganbo, breaking beneath Moro's power is dead!  R.I.P.") end
    return say(b .. " is dead!  R.I.P.") end
  if c == "pursue merus" then spot = "merus"; say("Merus says, 'Then we learn how to pull a world back out of him. Here are 1,000,000,000 zenni and 10,000 tokens.'"); return say("You have successfully tracked down Merus!") end
  if c == "shunt coil" then
    local h = HUM[spot]; shunted[#shunted + 1] = h[1]
    say("The coil settles. " .. #shunted .. " of three notes are quiet.")
    if #shunted == 3 then say("The drive is steady. Majora waits in the mess hall beyond the gallery.") end
    return
  end
  local to = G[spot .. "|" .. c]
  if to then
    if spot == "Brigade Airlock" and not hatch then return say("The inner hatch is closed.") end
    spot = to; say(spot)
    local h = HUM[spot]
    if h then say("The " .. h[1] .. " drive coil waits here."); say("The coil here hums " .. h[2] .. ". The manual control accepts 'shunt coil'.") end
    if spot:find("Guard Walk") and not guardsDone[spot] then guardUp = spot; say("The corridor guard turns to bar your way.") end
    if spot == "Brigade Mess Hall" and not shunted.m then shunted.m = true; boss = "Majora" end
    if spot == "Saganbo's Bridge" then boss = "Saganbo" end
  end
end
moro.stage("brigade")
run(600)
all = table.concat(sent, "|")
ok(all:find("look waybill|hail 846", 1, true), "reads the waybill, hails 846")
ok(guardsDone["Port Guard Walk"] and guardsDone["Starboard Guard Walk"], "kills both corridor guards")
ok(table.concat(shunted, ",") == "crown,starboard,port", "shunts low, middle, high: " .. table.concat(shunted, ","))
ok(all:find("de majora", 1, true) and all:find("de saganbo", 1, true) and LOG:find("Saganbo is down", 1, true), "Majora in the mess hall, then Saganbo on the bridge")
ok(spot == "merus" and LOG:find("Merus has the Brigade star chart", 1, true), "then pursues Merus with the star chart")
-- second time: the coils are already quiet, straight to Majora
ok(moro.coilsDone, "remembers the drive is steady")
sent, LOG, spot, hatch, shunted = {}, "", "space", false, {}
moro.stage("brigade")
run(300)
all = table.concat(sent, "|")
ok(not all:find("shunt coil", 1, true) and all:find("hail 846|e|e|e|n|de majora", 1, true), "coils already done: straight to Majora: " .. all:sub(-80))
ok(all:find("|enter|e|e|e|e|e|look waybill", 1, true), "five moves to the airlock, not six: " .. all:sub(1, 90))
-- again within ten minutes: the hatch is still open and the hail isn't answered
local realRespond = respond
respond = function(c)
  if c == "hail 846" then return say("Look...do we need to learn how to type again?") end
  return realRespond(c)
end
sent, LOG, spot, hatch, shunted = {}, "", "space", true, {}
moro.stage("brigade")
run(300)
all = table.concat(sent, "|")
ok(all:find("hail 846|e|e|e|n|de majora", 1, true), "hatch still open: hail unanswered, walks on east: " .. all:sub(-80))
respond = nil

-- 12. Hanaki's drill on Konats, then the First Seal archway in Otherworld
moro.stop()
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
local CALLS = { "release", "breath", "release", "edge", "edge", "release", "breath", "release" }
local where, ci, struck = nil, 0, false
local function nextCall()
  ci = ci + 1
  if ci > #CALLS then return say("The eight calls join into one movement. Hanaki nods. The archivist beside Sacred Kai World will show you the First Seal.") end
  say("Hanaki calls: " .. CALLS[ci] .. ". Answer 'sever " .. CALLS[ci] .. "' within four seconds.")
end
respond = function(c)
  if c == "enter vortex" then where = "konats"; return say("You step through the portal.") end
  if c == "survey" and where == "konats" then return say(" 5. Konaria Prime, go North") end
  if c == "survey 5 fly" then where = "prime"; return say("You land on the ground in front of Konaria Prime.") end
  if c == "n" and where == "prime" then where = "gate"; say("a lush forest"); return say("A Konatsu pagoda gate stands among the trees here, its doors painted with a sword.") end
  if c == "enter pagoda" then where = "pagoda"; return say("Konatsu Seal Hall Pagoda Gate") end
  if c == "n" and where == "pagoda" then where = "drill"; return say("Konatsu Drill Hall") end
  if c == "say drill" then return nextCall() end
  local w = c:match("^sever (%a+)$")
  if w then
    if ci == 1 and not struck then struck = true; return say("A strike. Repeat 'sever " .. w .. "' within four seconds.") end
    return nextCall()
  end
  if c == "recall" then where = "kk"; return say("King Kai's Planet") end
  if c == "fly" and where == "kk" then where = "kk2"; return say("You fly up into the air.") end
  if c == "fly" and where == "kk2" then where = "ow"; return say("You fly up high above the area!") end
  if c == "survey" and where == "ow" then return say(" 3. Sacred Kai World, go West") end
  if c == "survey 3 fly" then where = "skw"; return say("You land on the ground in front of Sacred Kai World.") end
  if c == "e" and where == "skw" then where = "arch"; say("a lush forest"); return say("An old stone archway stands on the empty plain here, older than the clouds around it.") end
  if c == "enter archway" then where = "hall"; return say("Hall of the First Seal Archway") end
  if c == "n" and where == "hall" then where = "ante"; return say("First Seal Antechamber") end
end
moro.line("Merus says, 'Hanaki keeps the seal hall on Konats, north of Konaria Prime. Use 'enter pagoda' and say 'drill' to Hanaki.'")
run(120)
all = table.concat(sent, "|")
ok(all:find("n|e|e|enter vortex|survey|survey 5 fly|n|enter pagoda|n|say drill|sever release|sever release|sever breath", 1, true), "Konats, the pagoda, the drill: " .. all:sub(1, 70))
ok(ci > #CALLS, "answers all eight calls (and the strike)")
ok(where == "ante" and LOG:find("With the Kai archivist", 1, true), "then Otherworld: Sacred Kai World, the archway, the archivist")
respond = nil

-- 13. the First Seal: read the five tablets, inscribe them in order, say seal
moro.stop()
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
local R = {}
local function lk(a, d, b, back) R[a .. "|" .. d] = b; R[b .. "|" .. back] = a end
lk("First Seal Antechamber", "w", "Sunken Alcove", "e")
lk("First Seal Antechamber", "e", "Pillared Alcove", "w")
lk("First Seal Antechamber", "n", "Seal Stair Landing", "s")
lk("Seal Stair Landing", "n", "Upper Alcove", "s")
lk("Upper Alcove", "w", "Quiet Alcove", "e")
lk("Upper Alcove", "e", "High Alcove", "w")
lk("Upper Alcove", "n", "Seal Floor", "s")
local TAB = { ["Sunken Alcove"] = "third mark is the wave", ["Pillared Alcove"] = "second mark is the eye",
  ["Upper Alcove"] = "first mark is the star", ["Quiet Alcove"] = "fifth mark is the root", ["High Alcove"] = "fourth mark is the sun" }
local at, inscribed, sealed = "First Seal Antechamber", {}, false
respond = function(c)
  if R[at .. "|" .. c] then at = R[at .. "|" .. c]; return say(at) end
  if c == "look tablet" and TAB[at] then return say("The " .. TAB[at] .. ".") end
  local g = c:match("^inscribe (%a+)$")
  if g and at == "Seal Floor" then
    inscribed[#inscribed + 1] = g
    if #inscribed == 5 then return say("The five marks join around the empty center. Keep your sealstone loose and say 'seal' to the archivist.") end
    return say(#inscribed .. " of five marks are in place.")
  end
  if c == "say seal" then sealed = at end
  if c == "look" then return say(at) end
end
moro.stage("seal")
run(60)
ok(table.concat(inscribed, ",") == "star,eye,wave,sun,root", "inscribes star, eye, wave, sun, root: " .. table.concat(inscribed, ","))
ok(sealed == "First Seal Antechamber", "then back down to the archivist and says seal there: " .. tostring(sealed))
-- moro stage seal say: from the Seal Floor with the marks in, just that
sent, LOG, at, sealed = {}, "", "Seal Floor", false
moro.stage("seal", "say")
run(20)
ok(sealed == "First Seal Antechamber" and table.concat(sent, "|") == "look|s|s|s|say seal", "moro stage seal say: down and say it: " .. table.concat(sent, "|"))
LOG = ""
moro.line("the Kai archivist says, 'The stone belongs to this seal. Take its pattern to the Patrol's Detention Level with your group, then report to Merus. Keep it for the tracker.'")
ok(LOG:find("on to Seven-Three", 1, true), "the archivist takes the seal: on to Seven-Three by itself (no group needed): " .. LOG)
respond = nil

-- 14. Seven-Three on the Detention Level, then the tracker and the Withered Planet
moro.stop()
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
local pos, merusN, landed = "x", 0, false
local DOWN = { ["Merus's Office|d"] = "Patrol Concourse", ["Patrol Concourse|d"] = "Brig Corridor", ["Brig Corridor|n"] = "Detention Level" }
respond = function(c)
  if c == "pursue merus" then
    merusN = merusN + 1; pos = "Merus's Office"
    if merusN == 2 then say("Merus says, 'The copy has shown us how to find its master. Here are 1,000,000,000 zenni and 10,000 tokens.'") end
    return say("You have successfully tracked down Merus!")
  end
  if DOWN[pos .. "|" .. c] then pos = DOWN[pos .. "|" .. c]; say(pos)
    if pos == "Detention Level" then say("Seven-Three's fingers drift toward your neck. Sever his reach before the next round!") end
    return
  end
  if c == "de seven" then return say("You receive Seven-Three's copy lattice.") end
  if c == "say tracker" then return say("Merus says, 'The tracker needs 172 seconds to settle.'") end
  if c == "leave" then return say("You fly up into the air.") end
  if c == "survey 13 fly" then return say("You have arrived at Withered Planet.") end
  if c == "land" then landed = true; return say("Cracked Landing") end
end
moro.stage("detention")
run(30)
all = table.concat(sent, "|")
ok(all:find("crecall|leave|pursue merus|d|d|n", 1, true) and all:find("|sever|", 1, true) and not all:find("sever reach", 1, true)
  and all:find("de seven", 1, true), "out to space, down to the Detention Level, sever (by itself), fights Seven-Three: " .. all)
ok(merusN == 2 and LOG:find("copy lattice loose", 1, true), "then the lattice back to Merus")
-- fought by hand, no run: the lattice still goes to Merus
sent, merusN = {}, 1
local wasAuto = moro.auto
moro.auto = true
moro.line("You receive Seven-Three's copy lattice.")
run(10)
ok(sent[1] == "pursue merus" and merusN == 2, "lattice from a fight by hand: pursues Merus: " .. table.concat(sent, "|"))
moro.auto = wasAuto
run(10)
sent = {}
moro.line("Merus says, 'The 'tracker' needs three minutes to settle. Explore the Withered Planet while I assemble it. Find Withered Planet at Space Map landmark 13.'")
run(30)
all = table.concat(sent, "|")
ok(all:find("say tracker|crecall|leave|survey 13 fly|land", 1, true) and landed, "says tracker, then flies to the Withered Planet and lands: " .. all)
respond = nil

-- 15. The Withered Planet veins, the Aoru elder, the Records Vault, then the raid signal
moro.stop()
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
local BACK = { n = "s", s = "n", e = "w", w = "e", u = "d", d = "u" }
local G = {}
for _, seg in ipairs(moro.TO_VEIN) do
  local here = seg[1]
  for k = 2, #seg do
    local d, r = seg[k][1], seg[k][2]
    G[here .. "|" .. d] = r; G[r .. "|" .. BACK[d]] = here; here = r
  end
end
local where, severed, vaulted, signalled = "Cracked Landing", {}, false, false
respond = function(c)
  if G[where .. "|" .. c] then
    where = G[where .. "|" .. c]; say(where)
    if where:find("Vein Chamber$") and not severed[where] then
      say("The vein wakes a guardian. Defeat it and 'sever vein'; either order will free this chamber.")
    end
    return
  end
  if c == "de husk" then return say("Your guardian falls. This chamber still needs its vein severed if you have not done so.") end
  if c == "sever vein" then return say("The vein calls: root. Answer 'sever root' within four seconds.") end
  if c == "sever root" then return say("The vein calls: edge. Answer 'sever edge' within four seconds.") end
  if c == "sever edge" then severed[where] = true; return say("You separate the stolen light. Your guardian can draw no more healing from this vein.") end
  if c == "pursue aoru" then where = "Elder's Niche"; return say("You have successfully tracked down the Aoru elder!") end
  if c == "pursue merus" then where = "Merus's Office"; return say("You have successfully tracked down Merus!") end
  if c == "e" and where == "Merus's Office" then where = "Records Vault"; vaulted = true
    say("Records Vault"); return say("The vault reads the stone and keeps a world that is no longer there. Return to Merus.") end
  if c == "w" and where == "Records Vault" then where = "Merus's Office"; say("Merus's Office")
    return say("Merus says, 'The veins are cut. He is starving now, and a starving thing comes out to feed.'") end
  if c == "leave" then return say("You fly up into the air.") end
  if c == "survey 13 fly" then return say("You have arrived at Withered Planet.") end
  if c == "signal" then signalled = true; return say("The Patrol beacon finds the sorcerer. Moro rises over the grey world.") end
end
moro.stage("veins")
run(120)
local n = 0; for _ in pairs(severed) do n = n + 1 end
ok(n == 3, "kills and severs all three veins: " .. n)
ok(vaulted and where == "Merus's Office", "elder, Merus, the vault and back to Merus: " .. where)
ok(LOG:find("on to Moro's raid", 1, true), "then on to the raid by itself (no group needed)")
run(30)
ok(signalled, "flies over the Withered Planet and signals")
respond = nil

-- 16. The final report
moro.stop()
for k in pairs(temps) do temps[k] = nil end
for k in pairs(timers) do timers[k] = nil end
sent, LOG = {}, ""
respond = function(c)
  if c == "pursue merus" then
    say("Merus sets the prisoner manifest beside Aoru's memory record. There is one thing left to put on file. Your final 'report', when you are ready.")
    return say("You have successfully tracked down Merus!")
  end
  if c == "say report" then return say("Moro's story is complete for this remort. Boss encounters you have already unlocked remain available.") end
end
moro.stage("final")
run(20)
all = table.concat(sent, "|")
local _, reports = all:gsub("say report", "")
ok(all:find("pursue merus|say report", 1, true) and reports == 1, "pursues Merus and says report once: " .. all)
ok(LOG:find("questline is done", 1, true), "announces the questline done")
respond = nil

-- moro start: from anywhere up to the Galactic King; into space without "You fly up" (already flying)
local function fresh()
  moro.stop()
  for k in pairs(temps) do temps[k] = nil end
  for k in pairs(timers) do timers[k] = nil end
  sent, LOG = {}, ""
end
fresh(); moro.auto = true
respond = function(c)
  if c == "leave" then say("Galactic Federation HeadQuarters"); return say("You can 'land' here.") end
  if c == "pursue merus" then say("Merus's Office"); return say("You have successfully tracked down Merus!") end
  if c == "d" then
    say("Command Deck")
    return say("the Galactic King says, 'The Galactic Patrol needs every officer it has. Something broke out of our deepest prison. Say 'breakout' if you will help.'")
  end
end
moro.command("start")
run(20)
all = table.concat(sent, "|")
ok(all == "crecall|leave|pursue merus|n|d|say breakout", "moro start: space, Merus, n, d, breakout: " .. all)
respond = nil

-- Merus points at the King before the questline: walk there
fresh()
moro.line("Merus says, 'The chief wants you on the command deck, north of the concourse.'")
ok(table.concat(sent, "|") == "n|d", "Merus's 'chief wants you': n, d to the Command Deck")

-- after a handover Merus may say nothing until you walk in again: step out and back in
fresh()
respond = function(c)
  if c == "pursue merus" then
    say("Merus says, 'A Kai seal, ten million years old, split down the middle. Whatever was in that vault is loose.'")
    return say("You have successfully tracked down Merus!")
  end
  if c == "n" then return say("Merus says, 'The escapees are feeding. Four worlds have gone grey in patches. Say 'ready' when you can go.'") end
  if c == "say ready" then
    return say("Merus says, 'Take this spectrometer and vial case. 'calibrate' on the maps of Earth, Vegeta, Iceria and Konats, starting from their landmarks.'")
  end
end
moro.stage("merus")
run(20)
moro.stop()
all = table.concat(sent, "|")
ok(all:find("pursue merus|s|n|say ready", 1, true), "sealstone handed in, Merus quiet: out and back in, say ready: " .. all)
ok(all:find("say ready|recall", 1, true) and LOG:find("Vials: off to Earth", 1, true), "the spectrometer starts the vials on all four worlds: " .. all)
respond = nil

-- Merus already asked: no stepping out
fresh()
respond = function(c)
  if c == "pursue merus" then
    say("Merus says, 'The escapees are feeding. Four worlds have gone grey in patches. Say 'ready' when you can go.'")
    return say("You have successfully tracked down Merus!")
  end
end
moro.stage("merus")
run(20)
all = table.concat(sent, "|")
ok(not all:find("|s|n", 1, true), "Merus already asked: no stepping out: " .. all)
respond = nil
moro.auto = false

-- the galley, another night: the first one asked repeats your question back (he has heard nothing else)
fresh(); moro.auto = true
moro.crew = { "Linguin", "Orzo", "Penna", "Fusill", "Rigatto" }
respond = function(c)
  local q = c:match("^interrogate (%a+)$")
  if q then
    local N = q:sub(1, 1):upper() .. q:sub(2)
    if q == "linguin" then say("A Patrol notice is taped to the galley wall: Seven-Three copies what he has just heard.") end
    say("You ask " .. N .. ": What would you do with a share of the Brigade's money?")
    if q == "linguin" then return say("Linguin repeats your question back to you, word for word.") end
    return say(N .. " answers: " .. ({ orzo = "Buy a ship.", penna = "Pay my debts.", fusill = "Lose it at cards.", rigatto = "Count it twice." })[q])
  end
end
moro.stage("interrogate")
run(30)
all = table.concat(sent, "|")
ok(all:find("interrogate rigatto|unmask linguin", 1, true), "Linguin repeated the question: asks everyone, unmasks Linguin: " .. all)
ok(moro.impostor({ { name = "A", text = "x" }, { name = "B", text = "x" } }, "Seven-Three copies what he has just heard.") == "B",
  "and still the one who repeats the answer before theirs")
respond = nil
moro.auto = false

-- Irico's log handed in, Merus quiet (as in the log): out and back in, say ready... no: he gives the radar
fresh(); moro.auto = true
respond = function(c)
  if c == "pursue merus" then
    say("Merus says, 'Saganbo's crew filed a flight plan for Namek. Prisoners do not file flight plans. Here are 1,000,000,000 zenni and 10,000 tokens.'")
    say("Merus's Office"); say("Status:  Normal")
    return say("You have successfully tracked down Merus!")
  end
  if c == "s" then say("Evidence Laboratory"); return say("Status:  Normal") end
  if c == "n" then
    say("Merus's Office"); say("Status:  Normal")
    return say("Merus says, 'The Brigade has gone to Namek for the dragon balls, to wish the Kai seal away. Say 'ready' and we beat them to it.'")
  end
end
moro.line("Irico reads the restored log aloud: Saganbo's crew filed a flight plan for Namek. Take that to Merus.")
run(20)
all = table.concat(sent, "|")
ok(all:find("pursue merus|s|n|say ready", 1, true), "Irico's log handed in, Merus quiet: out and back in, say ready: " .. all)
respond = nil

-- the galley again after a timeout: Linguin "has already answered you", but we saw him repeat the question
fresh(); moro.auto = true
moro.where = nil
moro.crew = { "Linguin", "Orzo", "Penna", "Fusill", "Rigatto" }
moro.heard = {}
moro.line("A Patrol notice is taped to the galley wall: Seven-Three copies what he has just heard.")
moro.line("Linguin repeats your question back to you, word for word.")
moro.answers = {}
local GOT = { orzo = "Pay off the flight school.", penna = "A new stove. A real one.", fusill = "Win it all back at cards.", rigatto = "Buy my own freighter and fire everyone." }
respond = function(c)
  local q = c:match("^interrogate (%a+)$")
  if q == "linguin" then return say("Linguin has already answered you.") end
  if q then
    local N = q:sub(1, 1):upper() .. q:sub(2)
    say("You ask " .. N .. ": What would you do with a share of the Brigade's money?")
    return say(N .. " answers: " .. GOT[q])
  end
end
moro.stage("interrogate")
run(30)
all = table.concat(sent, "|")
ok(all:find("interrogate rigatto|unmask linguin", 1, true), "already answered: remembers Linguin repeated the question, unmasks him: " .. all)

-- never saw it: says who it probably is, doesn't unmask on a guess
fresh(); moro.auto = true
moro.heard = {}
moro.stage("interrogate")
run(30)
all = table.concat(sent, "|")
ok(not all:find("unmask", 1, true) and LOG:find("probably Linguin", 1, true), "answer never seen: points at Linguin, no unmask: " .. all)
respond = nil

-- moro stage interrogate from Federation HQ (as in the log): flies back, boards, walks up, then asks
fresh(); moro.auto = true
moro.line("Galactic Federation HeadQuarters"); moro.line("Status:  Normal")
local route, at2 = { "Macareni Docking Collar" }, 1
for _, r in ipairs(moro.TO_GALLEY) do route[#route + 1] = r[2] end
respond = function(c)
  local function room(n) say(n); return say("Status:  Normal") end
  if c == "crecall" then return room("Galactic Federation HeadQuarters") end
  if c == "leave" then return say("You fly up into the air.") end
  if c == "survey 11 fly" then return say("You have arrived at Brigade Anchorage.") end
  if c == "enter" then at2 = 1; return room(route[1]) end
  if c == "n" and at2 < #route then at2 = at2 + 1; return room(route[at2]) end
  if c:match("^interrogate") then return say("Linguin has already answered you.") end
end
moro.stage("interrogate")
run(60)
all = table.concat(sent, "|")
ok(all:find("crecall|leave|survey 11 fly|enter|n|n|n|n|n|n|n|n|n|interrogate linguin", 1, true), "from HQ: back to the freighter and up to the galley first: " .. all)
ok(moro.where == "Macareni Galley", "ends in the galley")

-- from partway up the holds: looks, walks on up
fresh(); moro.auto = true
at2 = 6
moro.line(route[6]); moro.line("Status:  Normal")
respond = function(c)
  local function room(n) say(n); return say("Status:  Normal") end
  if c == "look" then return room(route[at2]) end
  if c == "n" and at2 < #route then at2 = at2 + 1; return room(route[at2]) end
end
moro.stage("interrogate")
run(40)
all = table.concat(sent, "|")
ok(all:find("look|n|n|n|n|interrogate linguin", 1, true) and not all:find("crecall", 1, true), "from the holds: walks on up to the galley: " .. all)
respond = nil
moro.where = nil
moro.auto = false

-- Namek: Zikar jumps you as you step east to the shrine door, and 'enter' is refused mid-fight
fresh(); moro.auto = true
local spot, zikar = nil, true
respond = function(c)
  if c == "enter vortex" then return say("You step through the portal.") end
  if c == "survey" then return say(" 5. Moori's Village, go North") end
  if c == "survey 5 fly" then spot = "village"; return say("You land on the ground in front of Moori's Village.") end
  if c == "e" and spot == "village" then
    spot = "door"; say("a grassy field")
    if zikar then zikar = false; return say("Zikar the Half-Breed flies out of nowhere and attacks you!") end
    return
  end
  if c == "enter" and spot == "door" then
    if fightingZ ~= false then return say("No way!  You're fighting for your life!") end
    spot = "shrine"; return say("Dragon Clan Shrine Door")
  end
  if c == "de zikar" then fightingZ = false; return say("Zikar the Half-Breed is dead!  R.I.P.") end
  if c == "n" and spot == "shrine" then return say("Dragon Clan Basin Hall") end
end
fightingZ = nil
moro.stage("namek")
run(60)
all = table.concat(sent, "|")
ok(all:find("e|enter|de zikar|enter|n", 1, true) and not all:find("de zikar|e|", 1, true), "Zikar at the shrine door: fights, enters again (doesn't step east again): " .. all)
respond = nil
moro.auto = false

-- AutoQuest's extras: sever warnings, adds, Hollow Vess, signal replies, say lost, the Kai Brand -------
fresh(); moro.auto = true
for _, w in ipairs({
  "Moro opens one hand, and the stars behind him dim. Sever before the next round!",
  "The planet below splits open. Moro is about to swallow everything on him. Sever yourself loose. Three rounds!",
  "Moro raises his hands the way Vorrac's Saiyan people do. His copied technique lands in two rounds! Sever it!",
  "Seven-Three copies your Kamehameha. Full Copy will strike in two rounds! Sever it now!" }) do
  sent = {}; say(w); run(1)
  ok(sent[1] == "sever", "sever warning answered: " .. w:sub(1, 40))
end
-- adds: the first one still up, in AutoQuest's order
fresh(); moro.auto = true; moro.addsUp = {}
say("Yunba crawls out of Moro's shadow!"); run(1)
ok(sent[1] == "target yunba" and sent[2] == "de yunba", "an add: turns on it: " .. table.concat(sent, "|"))
sent = {}; run(5); say("Seven-Three's husk lurches up beside him."); run(1)
ok(sent[1] == "target husk", "a higher one comes up: the husk first: " .. table.concat(sent, "|"))
sent = {}; run(5); say("Seven-Three's husk is dead!  R.I.P."); run(1)
ok(sent[1] == "target yunba", "husk dead: back to Yunba: " .. table.concat(sent, "|"))
sent = {}; run(5); say("Yunba is dead!  R.I.P."); run(1)
ok(#sent == 0 and next(moro.addsUp) == nil, "all adds down: nothing more")
say("Moro's gift sigil flares on the navigation table."); run(1)
ok(sent[2] == "de sigil", "Saganbo's sigil: " .. table.concat(sent, "|"))
moro.addsUp = {}
-- Shimorekka with a ki attack set
fresh(); moro.ki = "kishot"
moro.stage("radar"); sent = {}
say("The radar shrieks: Shimorekka is here, and the ball goes with them."); run(1)
ok(sent[#sent] == "kishot shimorekka", "Shimorekka: the ki attack: " .. tostring(sent[#sent]))
moro.ki = nil
-- Hollow Vess fades: calibrate again
fresh(); moro.stage("hunt"); sent = {}
say("Vess fades between one blow and the next."); run(1)
ok(sent[1] == "calibrate", "Hollow Vess fades: calibrate")
sent = {}; say("Nightbloom is still feeding here."); run(1)
ok(sent[1] == "de nightbloom", "an escapee still feeding: attack it: " .. tostring(sent[1]))
-- signal: wait for the boss reset, then signal again
fresh()
local signals = 0
respond = function(c)
  if c == "leave" then return say("You can 'land' here.") end
  if c == "survey 13 fly" then return say("You have arrived at Withered Planet.") end
  if c == "signal" then
    signals = signals + 1
    if signals == 1 then return say("The beacon finds nothing yet: the next boss reset is in 2 minutes.") end
    return say("The Patrol beacon finds the sorcerer. Moro rises over the grey world.")
  end
end
moro.stage("raid"); run(5)
ok(signals == 1 and LOG:find("signalling again in 2 min", 1, true), "boss reset: waits")
run(80)
ok(signals == 2 and LOG:find("fight him with your group", 1, true), "then signals again and Moro rises")
-- say lost
fresh()
respond = function(c)
  if c == "leave" then return say("You can 'land' here.") end
  if c == "pursue merus" then return say("You have successfully tracked down Merus!") end
end
moro.stage("lost"); run(5)
ok(table.concat(sent, "|"):find("pursue merus|say lost", 1, true), "moro stage lost: Merus, say lost")

-- the Kai Brand, every part in one go
fresh(); moro.auto = true; moro.brandWorld, moro.brandHeld = nil, nil
local spot, inscribed, tablets = nil, {}, {
  ["Sunken Alcove"] = { "The first older mark is the moon.", "The second older mark is the hand." },
  ["Pillared Alcove"] = { "The third older mark is the key." },
  ["Upper Alcove"] = { "The fourth older mark is the flame.", "The second mark is the eye." },
  ["Quiet Alcove"] = { "The fifth older mark is the sun." },
  ["High Alcove"] = { "The sixth older mark is the root.", "The seventh older mark is the wave." },
}
local function room(r) spot = r; say(r); say("Status:  NoQuit") end
local exits = {
  ["First Seal Antechamber"] = { n = "Seal Stair Landing", w = "Sunken Alcove", e = "Pillared Alcove" },
  ["Seal Stair Landing"] = { n = "Upper Alcove", s = "First Seal Antechamber" },
  ["Upper Alcove"] = { n = "Seal Floor", s = "Seal Stair Landing", w = "Quiet Alcove", e = "High Alcove" },
  ["Seal Floor"] = { s = "Upper Alcove" }, ["Sunken Alcove"] = { e = "First Seal Antechamber" },
  ["Pillared Alcove"] = { w = "First Seal Antechamber" }, ["Quiet Alcove"] = { e = "Upper Alcove" },
  ["High Alcove"] = { w = "Upper Alcove" },
}
local stone, starNight, crafted = 3, false, false
respond = function(c)
  if c == "fly" then return say("You fly up high above the area!") end
  if c == "survey" then return say(" 4. Sacred Kai World, go West"), say(" 6. Konaria Prime, go North"), say(" 5. Moori's Village, go North") end
  if c == "survey 4 fly" then spot = "kai"; return say("You land on the ground in front of Sacred Kai World.") end
  if c == "e" and spot == "kai" then spot = "arch"; return say("An old stone archway stands on the empty plain here") end
  if c == "enter archway" then spot = "hall"; return say("Hall of the First Seal Archway") end
  if c == "n" and spot == "hall" then return room("First Seal Antechamber") end
  if c == "look" and exits[spot] then return room(spot) end
  if exits[spot] and exits[spot][c] then return room(exits[spot][c]) end
  if c == "look seam" then return say("The first seal was never a lock. It was a promise.") end
  if c == "say brand" then
    say("The archivist lowers his voice. 'Four parts. The cold trace lies on Vegeta. The old stone lies on Namek.'")
    return
  end
  if c == "look tablet" then for _, t in ipairs(tablets[spot] or {}) do say(t) end; return end
  if c:find("^inscribe ") then
    inscribed[#inscribed + 1] = c:sub(10)
    if #inscribed == 7 then return say("Seven threads lift from the floor and knot into ink.") end
    return say(#inscribed .. " of seven older marks are in place.")
  end
  if c == "enter vortex" then spot = "surface"; return say("You step through the portal.") end
  if c == "radar" then
    if stone == 0 then return say("You lift a splinter of old stone from the dust.") end
    say("Old stone: " .. stone .. " squares, north east."); return
  end
  if (c == "n" or c == "e") and spot == "surface" then stone = math.max(0, stone - 1); return end
  if c == "survey 5 fly" then spot = "village"; return say("You land on the ground in front of Moori's Village.") end
  if c == "e" and spot == "village" then spot = "door"; return end
  if c == "enter" and spot == "door" then spot = "shrine"; return say("Dragon Clan Shrine Door") end
  if c == "n" and spot == "shrine" then spot = "basin"; return say("Dragon Clan Basin Hall") end
  if c == "s" and spot == "basin" then spot = "surface"; return end
  if c == "survey 6 fly" then spot = "konaria"; return say("You land on the ground in front of Konaria Prime.") end
  if c == "n" and spot == "konaria" then spot = "gate"; return say("A Konatsu pagoda gate stands among the trees here") end
  if c == "enter pagoda" then spot = "pagoda"; return say("Konatsu Seal Hall Pagoda Gate") end
  if c == "n" and spot == "pagoda" then spot = "drill"; return say("Konatsu Drill Hall") end
  if c == "say longdrill" then return say("Hanaki calls: breath. Answer within four seconds.") end
  if c == "sever breath" then return say("Hanaki calls: edge.") end
  if c == "sever edge" then return say("Current call: root.") end
  if c == "sever root" then return say("Hanaki places the severance cord in your hand.") end
  if c == "calibrate" then
    if not starNight then starNight = true; return say("The cold trace vanishes in the daylight.") end
    return say("You gather the drained starlight.")
  end
end
moro.stage("brand")
run(400)
local all = table.concat(sent, "|")
ok(moro.brandWorld == "Vegeta", "clue: the cold trace world is read: " .. tostring(moro.brandWorld))
ok(all:find("look seam", 1, true) and all:find("say brand", 1, true), "clue: look seam on the Seal Floor, say brand to the archivist")
ok(table.concat(inscribed, ",") == "moon,hand,key,flame,sun,root,wave", "ink: the seven older marks in order: " .. table.concat(inscribed, ","))
ok(all:find("radar", 1, true) and stone == 0, "stone: follows the radar to the splinter")
ok(all:find("say longdrill|sever breath|sever edge|sever root", 1, true), "cord: Hanaki's longdrill answered")
ok(all:find("calibrate", 1, true) and LOG:find("waiting for night", 1, true), "starlight: waits out the daylight, then calibrates")
ok(LOG:find("the archivist, to set the Kai Brand", 1, true), "craft: back to the archivist")
respond = nil
say("The archivist takes the four parts and begins setting the mark."); run(1)
ok(LOG:find("ready in twenty minutes", 1, true), "craft: twenty minutes")
say("The archivist folds the finished Kai brand into your hand."); run(1)
ok(moro.brandHeld, "the brand is in hand")
sent = {}
say("Moro, the World Devourer roars and the sky goes dark."); run(1)
ok(sent[1] == "brand moro", "in the raid: brand moro")
say("Moro, the World Devourer swings at you."); run(1)
ok(#sent == 1, "not again within five seconds")
say("The Kai brand sears into Moro's chest. Whatever he stole will fall from him whole."); run(6)
say("Moro, the World Devourer swings at you."); run(1)
ok(#sent == 1 and moro.branded, "branded: no more brand moro")
moro.branded = nil

-- gum repeat mid-stage: the case is held until moro has been idle a few seconds
fresh()
local held, released = {}, {}
gum = { hold = function(w, s) held[#held + 1] = w .. ":" .. tostring(s) end, release = function(w) released[#released + 1] = w end }
moro.stage("seal", "say")   -- something that runs and waits
moro.gumshoeStarting()
ok(held[1] == "MoroQuest:3600" and #released == 0, "a stage running: holds Gumshoe's case")
run(4)
ok(#released == 0, "still running: still held")
moro.stop()
run(10)
ok(released[1] == "MoroQuest", "idle again: lets the case go")
fresh(); held = {}
moro.gumshoeStarting()
ok(#held == 0, "nothing running: no hold")
gum = nil

-- Merus's "Say 'ready'" wrapped over two lines (seen 2026-12-05): still says ready
fresh(); moro.auto = true; now = now + 120
moro.line("Merus says, 'The Brigade has gone to Namek for the dragon balls, to wish the Kai seal away. Say ")
moro.line("'ready' and we beat them to it.'")
ok(table.concat(sent, "|") == "say ready", "wrapped Say 'ready': says ready: " .. table.concat(sent, "|"))
sent = {}
moro.line("Merus says, 'The Brigade has gone to Namek for the dragon balls, to wish the Kai seal away. Say ")
moro.line("'ready' and we beat them to it.'")
ok(#sent == 0, "wrapped again within a minute: not twice")
moro.auto = false

-- "Bring a group" for the Brigade ship: solo is fine, it starts by itself (once)
fresh(); moro.auto = true; now = now + 300
local brig = 0
local realBrigade = moro.brigade
moro.brigade = function() brig = brig + 1 end
moro.line("Merus says, 'Bring a group. Take the boarding tube east from the freighter's Docking Collar. At the ")
moro.line("Brigade Airlock use 'look waybill', then 'hail <code>' with your saved code.'")
run(3)
ok(brig == 1 and LOG:find("On to the Brigade ship", 1, true), "Bring a group: on to the Brigade ship by itself: " .. brig)
moro.line("Merus says, 'Bring a group. Take the boarding tube east from the freighter's Docking Collar.'")
run(3)
ok(brig == 1, "Merus says it again: not started twice")
moro.auto = false
moro.line("Merus says, 'Bring a group. Take the boarding tube east from the freighter's Docking Collar.'")
ok(LOG:find("moro stage brigade", 1, true), "auto off: just says moro stage brigade")
moro.brigade = realBrigade
