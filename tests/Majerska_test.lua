-- maj: Majerska's Cursed Canopy. Run from the repo root: lua tests/Majerska_test.lua
local now, id, timers, temps, inbox, sent = 0, 0, {}, {}, {}, {}
local respond
function send(c) sent[#sent + 1] = c; if respond then respond(c) end end
function cecho(s) LOG = (LOG or "") .. s end
function tempTimer(d, f) id = id + 1; timers[id] = { at = now + d, f = f }; return id end
function killTimer(i) if i then timers[i] = nil end end
function tempTrigger(t, f) id = id + 1; temps[id] = { t = t, f = f }; return id end
local RE = {
  [ [[^\s*(\d+)\. (.+), go \w+]] ] = function(l) local n, a = l:match("^%s*(%d+)%. (.+), go %a+"); if n then return { l, n, a } end end,
  [ [[^\[B\]\[]] ] = function(l) if l:find("^%[B%]%[") then return { l } end end,
  [ [[^[A-Z][\w' ]* who\?$]] ] = function(l) if l:match("^%u[%w' ]* who%?$") then return { l } end end,
  [ [[Try again in about (\d+) minute]] ] = function(l) local n = l:match("Try again in about (%d+) minute"); if n then return { l, n } end end,
}
function tempRegexTrigger(p, f) id = id + 1; temps[id] = { re = assert(RE[p], p), f = f }; return id end
function killTrigger(i) if i then temps[i] = nil end end
local function say(l) inbox[#inbox + 1] = l end
local function pump()
  while #inbox > 0 do
    local l = table.remove(inbox, 1)
    line = l
    maj.line(l)
    local ids = {}; for i in pairs(temps) do ids[#ids + 1] = i end; table.sort(ids)
    for _, i in ipairs(ids) do
      local t = temps[i]
      if t then
        if t.t and l:find(t.t, 1, true) then matches = { t.t }; t.f()
        elseif t.re then local m = t.re(l); if m then matches = m; t.f() end end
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
dofile("packages/Majerska/src/Majerska.lua")

local b = maj.parseBoss("[B][1,450,000,000,001]Kragul          - Majerska's Cursed Canopy: Cracking Branches and Boughs")
ok(b and b.name == "Kragul" and b.pl == 1450000000001 and b.room == "Cracking Branches and Boughs", "reads a padded boss line")

-- a model of the trip and the Canopy (the real `where` list)
local WHERE = [[
[B][1,021,013,972,463]Malakar the Damned - Majerska's Cursed Canopy: Lower Canopy
[B][1,350,000,000,001]Vorzeth the Banelord - Majerska's Cursed Canopy: Lower Canopy
[B][1,400,000,000,001]Zarvok the Planet Eater - Majerska's Cursed Canopy: Lower Canopy
[B][1,450,000,000,001]Kragul          - Majerska's Cursed Canopy: Cracking Branches and Boughs
[B][1,500,000,000,001]Xenthros Doomfist - Majerska's Cursed Canopy: Cracking Branches and Boughs
[B][1,600,000,000,001]Ragathar Voidbeam - Majerska's Cursed Canopy: Cracking Branches and Boughs
[B][1,650,000,000,001]Nyzakar the Spirit Leech - Majerska's Cursed Canopy: Dark and Gloomy Branches
[B][1,700,000,000,001]Draegon Maliceborn - Majerska's Cursed Canopy: Dark and Gloomy Branches
[B][1,750,000,000,001]Zel-zan Darkheart - Majerska's Cursed Canopy: Dark and Gloomy Branches
[B][1,800,000,000,001]Multar the Dreadful - Majerska's Cursed Canopy: Continously Shifting Offshoots
[B][1,850,000,000,001]Drazhion the Shade - Majerska's Cursed Canopy: Continously Shifting Offshoots
[B][1,900,000,000,001]Valbun          - Majerska's Cursed Canopy: High Canopy
[B][1,950,000,000,001]Xaldrak the Void Sorcerer - Majerska's Cursed Canopy: High Canopy
[B][1,550,000,000,001]Belzuron        - Majerska's Cursed Canopy: Cracking Branches and Boughs]]
local alive, byKey, path, killed, inside = {}, {}, {}, {}, false
for l in WHERE:gmatch("[^\n]+") do
  local x = maj.parseBoss(l); alive[x.name] = l; byKey[x.name:match("^(%S+)"):lower()] = x.name
end
local SURVEY = { "Frozen Valley", "Z Fighters HeadQuarters", "The Sacred Land", "Time Patrol HeadQuarters", "Majerska's Cursed Canopy", "Babidi's Spaceship" }
local rivalDone, here, ghost = false, nil, true
respond = function(c)
  if c == "recall" then path = {}
  elseif c == "s" then path[#path + 1] = c
  elseif c == "enter vortex" then assert(table.concat(path) == "ss"); say("You step through the portal."); say("a grassy field")
  elseif c == "survey" then
    say("Nearby Locations:")
    for i, a in ipairs(SURVEY) do say(string.format("%2d. %s, go North", i, a)) end
  elseif c == "survey 5 fly" then say("- Majerska's Cursed Canopy, go North."); say("You land on the ground in front of Majerska's Cursed Canopy.")
  elseif c == "enter" then inside = true
  elseif c == "where" then
    assert(inside, "where outside")
    say("Majerska's Cursed Canopy:")
    for l in WHERE:gmatch("[^\n]+") do if alive[maj.parseBoss(l).name] then say(l) end end
    say("o------------------------------------------------------------o")
  elseif c == "pursue jean" then say("You have successfully tracked down Jean!")
  elseif c:match("^pursue ") then
    local who = byKey[c:sub(8)]
    assert(who and alive[who], "pursue " .. c)
    if who == "Kragul" and not rivalDone then say("Transform the Changeling flies out of nowhere and attacks you!"); return end
    here = who
    say("You have successfully tracked down " .. who .. "!")
  elseif c == "de transform" then rivalDone = true; say("Transform the Changeling is dead!  R.I.P.")
  elseif c:match("^de ") then
    local who = byKey[c:sub(4)]
    assert(who == here, "attacking " .. tostring(who) .. " away from it")
    if who == "Valbun" and ghost then ghost = false; here = nil; say("Death Beam who?"); return end
    killed[#killed + 1] = who; alive[who] = nil
    say(who .. " is dead!  R.I.P.")
  end
end
maj.command("go")
run(300)
ok(#killed == 14 and next(alive) == nil, "all 14 dead")
ok(killed[1] == "Malakar the Damned" and killed[5] == "Xenthros Doomfist" and killed[6] == "Belzuron" and killed[14] == "Xaldrak the Void Sorcerer",
   "weakest first: " .. table.concat(killed, ", "))
local s = table.concat(sent, "|")
ok(s:find("recall|press button|s|s|enter vortex|survey|survey 5 fly|enter|where|pursue malakar|de malakar", 1, true), "travels, enters, reads where")
ok(s:find("pursue kragul|de transform|pursue kragul|de kragul", 1, true), "rival: fought, then the boss pursued again")
ok(s:find("de valbun|pursue valbun|de valbun", 1, true), "boss moved away (who?): pursued again")
ok(s:find("pursue zel-zan", 1, true), "hyphenated first name")
ok(s:find("de malakar|get all|pursue vorzeth", 1, true) and select(2, s:gsub("get all", "")) == 14, "get all after each of the 14")
ok(sent[#sent] == "pursue jean", "all dead: pursue jean (last sent: " .. tostring(sent[#sent]) .. ")")
ok(LOG:find("clear (14 killed)", 1, true), "says it's clear")
ok(next(temps) == nil and next(timers) == nil, "nothing left running")

-- a boss that can't be found is skipped, not looped on
alive = { ["Valbun"] = WHERE:match("[^\n]*Valbun[^\n]*") }
respond = function(c)
  if c == "where" then say(alive.Valbun)
  elseif c:match("^pursue ") then say("You sense no ki.") end
end
LOG, sent = "", {}
maj.command("kill")
run(120)
ok(not table.concat(sent, "|"):find("pursue jean", 1, true), "a boss skipped: no pursue jean")
ok(LOG:find("skipped: Valbun", 1, true) and next(temps) == nil and next(timers) == nil, "unreachable boss skipped, then done")
maj.command("kill"); maj.command("stop")
ok(next(temps) == nil and next(timers) == nil, "maj stop cleans up")

-- ---------------------------------------------------------------- maj witch
ok(maj.witchRow("[B][6,250,000,384]Dark Witch Majerska - Majerska's Cursed Canopy: Dark and Murky Swamp"), "reads her where row")
ok(not maj.witchRow("[P][1,000]Dark Witch Majerska - Majerska's Cursed Canopy: Lower Canopy")
   and not maj.witchRow("[Target: Dark Witch Majerska] [Rage: 0%]"), "not a player or the target line")

-- a model of the Earth trip, Babidi's Spaceship and the Canopy for the witch
local function witchWorld(o)
  local at, effigyThere, says, witchUp, inSwamp = nil, o.effigyThere, 0, o.witchUp, false
  local walk = {}
  return function(c)
    if c == "recall" then at, walk = nil, {}
    elseif c == "enter vortex" then say("You step through the portal.")
    elseif c == "survey" then
      for i, a in ipairs(SURVEY) do say(string.format("%2d. %s, go North", i, a)) end
    elseif c == "survey 5 fly" then at = "landed canopy"; say("You land on the ground in front of Majerska's Cursed Canopy.")
    elseif c == "survey 6 fly" then at = "landed ship"; say("You land on the ground in front of Babidi's Spaceship.")
    elseif c == "enter" then at = (at == "landed ship") and "ship" or "canopy"
    elseif at == "ship" and c:match("^[nsewud]$") then walk[#walk + 1] = c
      if table.concat(walk) == "nnnndddddddw" then at = "hidden" end
    elseif c == "get effigy" then
      if at == "hidden" and effigyThere then effigyThere = false; o.got = true; say("You get Cursed Effigy.")
      else say("You don't see that here.") end
    elseif c == "say Majerska" then
      assert(at == "hidden", "say away from the Hidden Room")
      says = says + 1
      say("You say, 'Majerska'")
      if says == 1 and o.cooldown then say("Try again in about 1 minutes.")
      else
        say("That's right! Never forget!")
        say("A concussive blast of magic disintegrates the pocket dimension.")
        say("A Cursed Effigy resides where the pocket dimension previously was.")
        effigyThere = true
      end
    elseif c == "where" then
      assert(at == "canopy", "where outside the Canopy")
      say("Majerska's Cursed Canopy:")
      if witchUp then say("[B][6,250,000,384]Dark Witch Majerska - Majerska's Cursed Canopy: Dark and Murky Swamp") end
      say("[B][1,021,013,972,463]Malakar the Damned - Majerska's Cursed Canopy: Lower Canopy")
    elseif c == "pursue hooded" then at = "treetop"; say("You have successfully tracked down Hooded Figure!")
    elseif c == "give effigy hooded" then
      assert(at == "treetop" and o.got ~= false, "give away from the Hooded Figure")
      say("You give Cursed Effigy to Hooded Figure.")
      say("Hooded Figure channels mystic energy into the effigy only for it to explode in a burst of stardust.")
      say("[Quest: Dark Witch Majerska] Ah.. you found my effigy.  No matter.")
      say("A Cursed Portal shimmers into existence.")
      witchUp = true
    elseif c == "look" and at == "treetop" then
      say("Majerska's Cursed Canopy: Gloomy Treetop")
      if witchUp then say((o.twoPortals and "( 2) " or "") .. "A Cursed Portal shimmers ominously here.") end
    elseif c == "enter cursed" then assert(at == "treetop" and witchUp); at = "swamp"; inSwamp = true
    elseif c == "pursue majerska" then assert(inSwamp); say("You're already in the same room!!")
    elseif c == "de majerska" then
      say("Dark Witch Majerska summons a deadly spirit from hell!")
      say("Dark Witch Majerska is dead!  R.I.P.")
      o.killed = true
    end
  end
end

-- no effigy: Canopy first (she isn't up), then the Spaceship (cooldown, then say), back, give, portal, fight
MSDP = { Player = { BasePl = 132000000000 }, Inventory = {} }
local W1 = { cooldown = true }
respond = witchWorld(W1); LOG, sent = "", {}
maj.command("witch")
run(200)
s = table.concat(sent, "|")
ok(W1.killed, "the witch is dead")
ok(s:find("recall|press button|s|s|enter vortex|survey|survey 5 fly|enter|where|"
  .. "recall|press button|s|s|enter vortex|survey|survey 6 fly|enter|n|n|n|n|d|d|d|d|d|d|d|w|get effigy|say Majerska|", 1, true),
  "checks where in the Canopy, then fetches the effigy from Babidi's Spaceship")
ok(s:find("say Majerska|say Majerska|get effigy|recall", 1, true) and LOG:find("cooling down: trying again in about 1 min", 1, true),
  "cooldown: waits and says it again, then picks the effigy up")
ok(s:find("survey 5 fly|enter|where|pursue hooded|give effigy hooded|look|enter cursed|pursue majerska|de majerska|get all", 1, true),
  "back to the Canopy, gives the effigy, enters the portal and kills her")
ok(LOG:find("Dark Witch Majerska defeated", 1, true) and not s:find("pursue malakar", 1, true) and not s:find("pursue jean", 1, true),
  "witch mode leaves the Canopy bosses alone")
ok(next(temps) == nil and next(timers) == nil, "witch: nothing left running")

-- carrying the effigy: no Spaceship trip
MSDP.Inventory = { { name = "Cursed Effigy" } }
local W2 = {}
respond = witchWorld(W2); LOG, sent = "", {}
maj.command("witch")
run(60)
s = table.concat(sent, "|")
ok(W2.killed and not s:find("survey 6 fly", 1, true) and s:find("where|pursue hooded|give effigy hooded", 1, true), "effigy carried: straight to the Hooded Figure")

-- she's up already: to the portal, no give
local W3 = { witchUp = true }
respond = witchWorld(W3); LOG, sent = "", {}
maj.command("witch")
run(60)
s = table.concat(sent, "|")
ok(W3.killed and not s:find("give", 1, true) and s:find("where|pursue hooded|look|enter cursed", 1, true), "already summoned: her portal, no give")

-- two portals: stop, don't guess
local W4 = { witchUp = true, twoPortals = true }
respond = witchWorld(W4); LOG, sent = "", {}
maj.command("witch")
run(60)
ok(not W4.killed and not table.concat(sent, "|"):find("enter cursed", 1, true) and LOG:find("More than one Cursed Portal", 1, true)
   and next(temps) == nil and next(timers) == nil, "two portals: stops")

-- the legendary Majerska's Cursed Effigy is carried too: don't give
MSDP.Inventory = { { name = "Cursed Effigy" }, { name = "Majerska's Cursed Effigy" } }
respond = witchWorld({}); LOG, sent = "", {}
maj.command("witch")
run(60)
ok(not table.concat(sent, "|"):find("give", 1, true) and LOG:find("put it away", 1, true), "legendary effigy carried: no give")

-- too weak
MSDP = { Player = { BasePl = 4000000000 } }
LOG, sent = "", {}
maj.command("witch")
ok(#sent == 0 and LOG:find("needs 5,000,000,000 base PL (you have 4,000,000,000)", 1, true), "under 5 billion base PL: refused")
MSDP = nil
ok(next(temps) == nil and next(timers) == nil, "nothing left running")

print("\nmaj: ALL PASSED")
