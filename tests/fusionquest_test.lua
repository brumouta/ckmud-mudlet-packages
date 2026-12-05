-- fus: the West Capital fusion questline, end to end against a model of the game built from the
-- logs. Run from the repo root: lua tests/fusionquest_test.lua
local now, id, timers, inbox, sent = 0, 0, {}, {}, {}
local respond
function send(c) sent[#sent + 1] = c; if respond then respond(c) end end
function cecho(s) LOG = (LOG or "") .. s end
function tempTimer(d, f) id = id + 1; timers[id] = { at = now + d, f = f }; return id end
function killTimer(i) if i then timers[i] = nil end end
function getEpoch() return now end
local function say(l) inbox[#inbox + 1] = l end
local function pump() while #inbox > 0 do fus.line(table.remove(inbox, 1)) end end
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
dofile("packages/FusionQuest/src/FusionQuest.lua")

-- every walk the helper will make, in order: the model checks each move against it
local moves = {}
for _, st in ipairs(fus.STAGES) do
  for _, s in ipairs(st[3]) do if st[1] ~= "settle" and s.go and #s.go <= 1 then moves[#moves + 1] = { dir = s.go, room = s.room, stage = st[1] } end end
end
local cursor, combat, enemy, here = 0, false, nil, "Kame House"
local count = { crate = 0, bench = 0, androids = 0, k = 0 }
local soldierDone, path, zeno, drill, kai = false, {}, false, nil, nil
local itFails = 0   -- how many instant transmissions to King Kai fail before one works
local function prompt()
  say("[Time: 12:00]")
  if combat then say("[Target: " .. combat .. "] [Rage: 0%]") end
  say("[Kaioken: 120/120 ] ")
  say("[Pl: 152,155,348,008 100% | Ki: 100% | Fatigue: 0%] [SP] [FLY][1/39007x G]")
end
local function room(name, ...)
  here = name
  say(name); say("Status:  Normal"); say("Gravity: Normal    Regen: Normal")
  for _, l in ipairs({ ... }) do say(l) end
  prompt()
end
local ENEMY = {  -- keyword -> { death line, room it waits in }
  courier = "a nervous courier is dead!  R.I.P.", foreman = "the Bay 9 foreman is dead!  R.I.P.",
  drone = "a Tuffle war drone is dead!  R.I.P.", turles = "Ghost Turles is dead!  R.I.P.",
  slug = "Ghost Lord Slug is dead!  R.I.P.", cooler = "Ghost Cooler is dead!  R.I.P.",
  frieza = "Ghost Frieza is dead!  R.I.P.", soldier = "a ghost soldier is dead!  R.I.P.", hatchiyack = "Full Power Hatchiyack is dead!  R.I.P.",
}
local SPAWN = {
  ["Market Stairs Lane"] = { "courier", "A skinny courier with a satchel under his arm comes up the market stairs and freezes." },
  ["Warehouse Bay 9"] = { "foreman", "The Bay 9 foreman chews a cigar beside the freight lift." },
  ["Generator Chamber"] = { "drone", "Something clicks awake beside the machine: a spider legged war drone of riveted steel." },
  ["Valve Room, First Floor"] = { "turles", "He stands between you and the valve. Put him down, then shut the valve." },
  ["Valve Room, Second Floor"] = { "slug", "He stands between you and the valve. Put him down, then shut the valve." },
  ["Valve Room, Third Floor"] = { "cooler", "He stands between you and the valve. Put him down, then shut the valve." },
  ["Valve Room, Fourth Floor"] = { "frieza", "He stands between you and the valve. Put him down, then shut the valve." },
  ["The Machine Floor"] = { "hatchiyack", "Hatchiyack's head turns. It has found you." },
}
local DRILL = { gravity = { "point", "swing", "point", "step left", "step left", "point" },
                hangar = { "step left", "step left", "step right", "step left", "point", "point", "point", "point" } }
local PURSUE = {
  doberman = function()
    if fus.stage == "doberman" then
      say("Chief Doberman stands, which he does not do for many people, stamps your case file CLOSED, keeps it with the manifest.")
    end
    room("Chief's Office", "Chief Doberman glares at a corkboard of reports.")
    say("You have successfully tracked down Chief Doberman!")
  end,
  bulma = function()
    if fus.stage == "gas" and count.vial then say("Bulma takes the vial, the scrap and the mask, holds the scrap up to the light, and goes very quiet.") end
    room("Bulma's Workshop", "Bulma frowns at a schematic, a screwdriver behind one ear.")
    say("You have successfully tracked down Bulma!")
  end,
  ["dr briefs"] = function() room("Dr. Briefs' Laboratory"); say("You have successfully tracked down Dr. Briefs!") end,
  raichi = function()
    say("The purple haze in the doorway closes your throat. You back away, coughing.")
    room("Tongari Square"); say("Your path is blocked. You lose the trail.")
  end,
  king = function()
    say("King Kai exclaims, 'Somen sent you? The dance! Timing is my art. But first: why did the Saiyan bring a ladder to the fight? To reach the next level!'")
    say("King Kai says, '...Well? Go on. Laugh.'")
    room("King Kai's Living Room"); say("You have successfully tracked down King Kai!")
  end,
  vegeta = function() room("Gravity Room West"); say("You have successfully tracked down Vegeta!") end,
}
local AT = {   -- command -> room it has to be done in, and what it prints
  ["say case"] = { "Chief's Office", "The chief hands you a thin case file." },
  ["free engineer"] = { nil, "You snap the chain off the bench." },
  ["pull breaker"] = { "The Core", "Testchar hauls the main breaker down. Every light in the factory flickers." },
  ["say sixteen"] = { "Bulma's Workshop", "Bulma says, 'I want him. Three crates of his parts are still down there.'" },
  ["say air"] = { nil, nil },
  ["read monitor"] = { nil, "You thumb the little screen awake. AIR QUALITY POOR." },
  ["search"] = { nil, "Under a tarp stamped with a red star you find Sixteen's arm assembly, heavy and cold." },
  ["say gas"] = { "Bulma's Workshop", "Bulma pushes a mask capsule into your hands and snaps it on your face before you can argue." },
  ["collect sample"] = { "Generator Chamber", "You cap a vial of the purple gas at the vent." },
  ["throw 211 n"] = { "Tongari Square", "You thumb the button and throw. The capsule pops into a cloud of clean, cold air." },
  ["watch"] = { "Blueprint Archive", "A small capsule earpiece is taped under the screen, with a note in Bulma's handwriting." },
}
respond = function(c)
  -- travel: recall, the Zeno Button, the vortex, the survey
  if c == "recall" then zeno = false; room("King Kai's Planet"); return end
  if c == "press button" then zeno = true; room("A Grand Atrium"); return end
  if zeno and (c == "s") then return room(here == "A Grand Atrium" and "A mysterious room" or "A mysterious room") end
  if c == "enter vortex" then zeno = false; say("You step through the portal."); room("a grassy field"); return end
  if c == "fly" then if here == "King Kai's Planet" and not path.flying then path.flying = true; say("You fly up into the air.") else say("You fly up high above the area!"); room("North Kai Planet") end return end
  if c == "survey" then
    say("Nearby Locations:")
    if here == "North Kai Planet" then say(" 5. Otherworld Tournament Arena, go South")
    else say(" 5. Majerska's Cursed Canopy, go North"); say("21. West Capital, go North") end
    return
  end
  if c == "survey 21 fly" then say("- West Capital, go North."); room("West Capital"); say("You land on the ground in front of West Capital."); return end
  if c == "survey 5 fly" then room("Otherworld Tournament Arena"); say("You land on the ground in front of Otherworld Tournament Arena."); return end
  if c == "enter" then
    if here == "West Capital" then room("West Capital Gate") return end
    if here == "Otherworld Tournament Arena" then
      room("Arena Sidewalk", "Somen the Metamoran dance master says, 'The steps are easy. The timing is not, and timing is King Kai's art.'")
    end
    return
  end
  local function joke()
    say("King Kai exclaims, 'Somen sent you? The dance! Timing is my art. But first: why did the Saiyan bring a ladder to the fight? To reach the next level!'")
    say("King Kai says, '...Well? Go on. Laugh.'")
  end
  -- by instant transmission he says nothing until you walk out and back in (from a log)
  local function kaiArrives(byIT) count.laughed = false; room("King Kai's Living Room", "[MENTOR] King Kai is standing here."); if not byIT then joke() end end
  if c == "focus 'instant' king kai" then
    say("Okay.")
    if itFails > 0 then itFails = itFails - 1; say("You failed."); prompt(); return end
    say("You touch two fingers to your forehead and disappear suddenly."); kaiArrives(true); return
  end
  if c == "crecall" then return room("Capsule Corp Ship") end
  if c == "leave" then room("Outer Space", "You can 'land' here."); return end
  if c == "pursue king kai" then
    assert(here == "Outer Space", "pursue king kai from " .. here)
    kaiArrives(); say("You have successfully tracked down King Kai!"); prompt(); return
  end
  if c:match("^pursue ") then
    local who = c:sub(8)
    if fus.stage == "gas" and who == "bulma" and count.vial == nil and cursor > 0 then count.vial = false end
    assert(PURSUE[who], "pursue " .. who); PURSUE[who](); prompt(); return
  end
  -- fights
  local kw = c:match("^k (.+)$")
  if kw then
    count.k = count.k + 1
    if kw == "android" then
      assert(here == "The Core", "androids away from the core")
      local names = { "Android 15", "Android 14", "Super Android 13" }
      local n = names[count.androids + 1]
      if not n then say("They aren't here."); return end
      combat = n; prompt()
      -- Android 14 eyes the core; Super 13's red sphere is aimed at you: run, come back (AutoQuest's lines)
      if n == "Android 14" then tempTimer(1, function() say("Android 14's eyes slide to the glowing core on the floor.") end) end
      if n == "Super Android 13" and not count.bombed then
        count.bombed = now
        tempTimer(1, function() say("The red sphere swells over his head, aimed at Testchar. Get out from under it!") end)
        return
      end
      tempTimer(3, function()
        if combat ~= n then return end
        combat = false; count.androids = count.androids + 1; say(n .. " is dead!  R.I.P."); prompt()
      end)
      return
    end
    if enemy ~= kw then say("They aren't here."); return end
    combat = kw; prompt()
    if kw == "drone" then tempTimer(1, function() say("The drone's tanks hiss. It is about to spray raw gas: cover your face!") end) end
    if kw == "turles" then
      tempTimer(1, function() say("Ghost Turles draws one long arm back and back and back.") end)
      tempTimer(2, function() say("It is feeding on the gas; shut the valve to starve it.") end)
    end
    if kw == "hatchiyack" then   -- jams the generator twice, not while the capsule cools; the haze clears, no death line
      tempTimer(1, function() say("A ring of ghost fire gathers around him.") end)
      tempTimer(1.5, function() say("You pop Capsule 211 open at the generator with a burst of antidote.") end)
      tempTimer(2, function() say("Hatchiyack's chest opens and a green glow gathers there, aimed at Testchar.") end)
      tempTimer(2.5, function() say("Capsule 211 hums again, ready.") end)
      tempTimer(3, function() say("The glow in Hatchiyack's chest is blinding now.") end)
      tempTimer(4, function() combat = false; enemy = nil; say("The purple haze in the tower starts, at last, to clear."); prompt() end)
      return
    end
    tempTimer(4, function() combat = false; enemy = nil; say(ENEMY[kw]); prompt() end)
    return
  end
  -- fight reactions
  if c == "smash core" then assert(here == "The Core"); count.smash = (count.smash or 0) + 1; say("Testchar brings a heel down on the core."); return end
  if c == "cover" then count.cover = (count.cover or 0) + 1; say("You pull the mask tight over your face."); return end
  if c == "whistle" then count.whistle = (count.whistle or 0) + 1; say("You whistle. The arm stops."); return end
  if c == "jam generator" then count.jam = (count.jam or 0) + 1; return end
  if c == "shut valve" and combat then count.midvalve = (count.midvalve or 0) + 1; say("You wrench the valve a turn."); return end
  if c == "flee" then
    assert(here == "The Core" and combat == "Super Android 13", "flee in " .. here)
    combat = false; count.fled = now; say("You flee north."); room("Core Antechamber"); return
  end
  if c == "s" and here == "Core Antechamber" and count.fled and not count.back then
    count.back = now; return room("The Core")
  end
  -- the drills and King Kai
  if c == "laugh" then count.laughed = true; say("King Kai says, 'HA! You laughed! Nobody laughs! All right, all right, I will teach you. Walk out and back in when you are ready, and I will call the steps.'"); return end
  if drill then
    local want = drill.calls[drill.i]
    assert(c == want, "drill: sent " .. c .. ", wanted " .. tostring(want))
    say(c:match("(%a+)$") .. "!")
    drill.i = drill.i + 1
    if drill.calls[drill.i] then say("Next: " .. drill.calls[drill.i])
    else say("Fuuu... sion... HA!"); say(drill.finish); drill = nil end
    return
  end
  if c == "drill" then
    local calls = assert(DRILL[fus.stage], "drill in stage " .. fus.stage)
    assert(here == (fus.stage == "gravity" and "Gravity Room South" or "Capsule Corp Hangar"), "drill in " .. here)
    drill = { calls = calls, i = 1, finish = fus.stage == "gravity" and "Bulma, in your ear: Good. Now the hangar. Sixteen is waiting, and so am I."
                                                     or "Bulma, in your ear: That is it. That is the dance. Now go and do it with somebody real." }
    say(#calls .. " calls, 4 seconds each. First: " .. calls[1]); prompt()
    return
  end
  if kai then
    assert(c == kai.calls[kai.i], "king kai: sent " .. c); kai.i = kai.i + 1
    say(c:match("(%a+)$") .. "!")
    if not kai.calls[kai.i] then say("Fuuu... sion... HA!"); say("King Kai, faintly: Not bad! Not bad at all."); kai = nil end
    return
  end
  -- Bulma's bench: out and back in
  if fus.stage == "bench" and (c == "e" or c == "w") then
    if c == "e" then return room("Capsule Corp Residence Hall") end
    count.bench = count.bench + 1
    room("Bulma's Workshop", "Bulma frowns at a schematic, a screwdriver behind one ear.")
    if count.bench == 1 then say("Bulma says, 'He is on my bench. Walk back in in about 3 minutes.'")
    elseif count.bench == 2 then say("On Bulma's bench a huge android with a red mohawk opens his eyes, looks at the ceiling.")
    else say("Bulma holds up a capsule with 211 painted on it in her father's small neat hand.") end
    return
  end
  if fus.stage == "kaikai" and (c == "s" or c == "n") then
    if c == "s" then return room("King Kai's House") end
    room("King Kai's Living Room", "[MENTOR] King Kai is standing here.")
    if not count.laughed then return joke() end
    say("King Kai exclaims, 'Listen once, then do it back to me in order, five seconds a step: point, point, step left, swing. Go!'")
    kai = { calls = { "point", "point", "step left", "swing" }, i = 1 }
    return
  end
  -- quest commands
  if c == "inspect crate" then
    count.crate = count.crate + 1
    say("You peel back a price sticker. Under it is an older label, and under that, stamped small and neat, a red star.")
    if count.crate == 3 then say("The same red star, all three crates. A stall keeper sees you looking.") end
    return
  end
  if c == "shut panel" then
    assert(here:find("Control Booth"), "shut panel in " .. here)
    if here == "Line A Control Booth" then say("You punch in the engineer's birthday."); say("All three lines are dead.")
    elseif here == "Line B Control Booth" then say("You punch in Bulma's birthday.")
    else say("Four zeroes. The line shudders, coughs and dies.") end
    return
  end
  if c == "shut valve" then
    assert(here:find("^Valve Room") and enemy == nil, "shut valve in " .. here .. " with " .. tostring(enemy))
    say(here == "Valve Room, Fourth Floor" and "The last valve closes. The way to the machine floor is open." or "The valve shuts. The stairs up clear.")
    return
  end
  if c == "listen" then
    say("You stand beside Sixteen and listen.")
    if here == "Dream Land Fountain Plaza" then say("Android 16 says, 'I remember where it is. Gero's last lab.'") end
    say("Sixteen nods once and walks off toward somewhere with more birds.")
    return
  end
  if c == "say air" then
    if here == "Bulma's Workshop" then say("Bulma says, 'Ask him about the air; his lab is at the end of the west gallery.'")
    else say("Dr. Briefs says, 'Read each one and the numbers will come straight here.'") end
    return
  end
  if c == "get all" then assert(here == "The Machine Floor" and fus.stage == "tower", "get all in " .. here); count.loot = (count.loot or 0) + 1; say("You get a Hatchiyack core from the corpse of Full Power Hatchiyack."); return end
  if c == "collect sample" then count.vial = true end
  if AT[c] then
    local a = AT[c]
    assert(not a[1] or here == a[1], c .. " in " .. here)
    if a[2] then say(a[2]) end
    return
  end
  -- a move: has to be the next walk, and not in the middle of a fight
  if #c <= 1 then
    -- a ghost soldier jumps you on the way out of the Executive Hall (from a log)
    if here == "Executive Hall" and c == "e" and not count.ambush then
      count.ambush = true; enemy = "soldier"; combat = "a ghost soldier"
      say("No way!  You're fighting for your life!"); prompt(); return
    end
    assert(not combat, "moved " .. c .. " while fighting")
    cursor = cursor + 1
    local m = moves[cursor]
    assert(m and m.dir == c, "move " .. cursor .. ": sent " .. c .. ", wanted " .. (m and m.dir or "none") .. " (" .. fus.stage .. ")")
    if m.room == "Bulma's Workshop" and fus.stage == "report" then
      room("Bulma's Workshop", "Bulma says, 'You are back! And in one piece! Sit. Tell me everything.'",
           "Bulma says, 'Dad's Blueprint Archive, through the west gallery: watch the recording.'")
    elseif m.room == "Tongari Tower Lobby" then
      room("Tongari Tower Lobby")
    elseif m.room == "Lift Bottom" and not soldierDone then
      soldierDone = true
      combat = "a Red Ribbon soldier"
      room("Lift Bottom", "A Red Ribbon soldier patrols with a rifle across his chest.")
      tempTimer(5, function() combat = false; say("a Red Ribbon soldier is dead!  R.I.P."); prompt() end)
    else
      local sp = SPAWN[m.room]
      if sp then enemy = sp[1] end
      room(m.room, sp and sp[2] or nil)
    end
    return
  end
  error("unexpected command: " .. c)
end

fus.command("stage", "case")
fus.command("start")
run(4000)
local s = table.concat(sent, "|")
ok(fus.stage == "done", "every stage done (stage: " .. fus.stage .. ")")
ok(cursor == #moves, "every walk made: " .. cursor .. " of " .. #moves)
ok(s:find("^recall|press button|s|s|enter vortex|survey|survey 21 fly|enter|pursue doberman|say case"), "travels to West Capital, takes the case")
ok(count.crate == 3, "three crates inspected")
ok(s:find("k courier", 1, true) and s:find("k foreman", 1, true), "courier and foreman fought")
ok(s:find("pull breaker|k android", 1, true) and count.androids == 3, "breaker pulled, all three androids fought (re-attacks between them)")
ok(count.smash == 3, "smash core when Android 14 eyes it, and after 15 and 14 go down (" .. tostring(count.smash) .. ")")
ok(count.fled and count.back and count.back - count.bombed >= 21 and count.back - count.bombed <= 23,
   "red sphere aimed at you: flee, back to the core after about 21s, then the fight goes on")
ok(count.cover == 1, "the drone's gas spray: cover")
ok(count.whistle == 1 and count.midvalve == 1, "valve ghost: whistle at the long arm, shut valve when it feeds")
ok(count.jam == 2, "Hatchiyack: jam generator twice, not while Capsule 211 cools")
ok(s:find("say sixteen|say air", 1, true), "Bulma asked about Sixteen and the air")
ok(select(2, s:gsub("read monitor", "")) == 4 and select(2, s:gsub("search", "")) == 3, "four monitors read, three crates searched")
ok(s:find("say gas", 1, true) and s:find("k drone|cover|collect sample", 1, true), "mask, drone (cover from its gas), sample")
ok(count.bench == 3, "Bulma's bench: back in until Capsule 211 (3 visits)")
ok(select(2, s:gsub("listen", "")) == 3, "listened with Sixteen three times")
ok(s:find("throw 211 n|n|u", 1, true), "Capsule 211 at the tower door, then in")
ok(count.ambush and s:find("k cooler|shut valve|n|e|k soldier|e|u", 1, true), "jumped by a ghost soldier on the way: fought back, then walked on")
for _, g in ipairs({ "turles", "slug", "cooler", "frieza" }) do
  local at = s:find("k " .. g, 1, true)
  ok(at and s:find("shut valve", at, true), g .. " beaten, valve shut")
end
ok(s:find("k hatchiyack|jam generator|jam generator|get all", 1, true) and count.loot == 1,
   "Hatchiyack fought until the haze clears, then all his loot picked up")
ok(s:find("pursue dr briefs|e|n|watch", 1, true), "Goku's recording watched")
ok(s:find("recall|fly|fly|survey|survey 5 fly|enter", 1, true), "flies to the Otherworld Tournament Arena")
ok(s:find("enter|focus 'instant' king kai|s|n|laugh|s|n|point|point|step left|swing", 1, true), "King Kai: instant transmission, out and back in for the joke, laugh, out and back in, the dance in order")
ok(s:find("pursue vegeta|e|drill|point|swing|point|step left|step left|point", 1, true), "gravity drill answered call by call")
ok(s:find("drill|step left|step left|step right|step left|point|point|point|point", 1, true), "hangar drill answered call by call")
ok(LOG:find("Fuse with another player", 1, true), "ends telling you to fuse with another player")
ok(next(timers) == nil, "nothing left running")

-- King Kai when instant transmission keeps failing: space, then pursue
fus.command("stage", "kaikai")
itFails, sent, LOG = 2, {}, ""
local model = respond
respond = function(c) if fus.stage == "kaikai" then model(c) end end   -- just this stage; the next one gets no answers
fus.command("start"); run(120)
respond = model
s = table.concat(sent, "|")
ok(s:find("^focus 'instant' king kai|focus 'instant' king kai|crecall|leave|pursue king kai|laugh|s|n|point", 1, false) ~= nil, "two failed instant transmissions, then crecall, leave, pursue king kai, the dance")
ok(fus.stage == "gravity", "on to the gravity room after King Kai (stage: " .. fus.stage .. ")")
fus.stop(true)

-- back in the tower after a stop: pursue raichi climbs to the floor with the open valve
fus.command("stage", "tower")
sent, LOG = {}, ""
for i, m in ipairs(moves) do if m.room == "Valve Room, Fourth Floor" then cursor = i end end
fus.airUntil = now + 1800   -- the capsule thrown a minute ago: clean air for the climb
local resume, ri = { { "d", "Upper Stairs, Fourth Floor" }, { "e", "Tank Farm" }, { "s", "Valve Room, Fourth Floor" } }, 0
local raichi = PURSUE.raichi
PURSUE.raichi = function()
  room("Machine Floor Landing", "The haze on the stairs above is too thick to climb through. This floor's valve is still open: beat the ghost in its valve room, then shut the valve.")
  say("Your path is blocked. You lose the trail.")
end
respond = function(c)
  if fus.stage ~= "tower" then return end
  if ri < #resume and #c <= 1 then
    ri = ri + 1; local r = resume[ri]
    assert(c == r[1], "resume move " .. ri .. ": sent " .. c .. ", wanted " .. r[1])
    local sp = SPAWN[r[2]]; if sp then enemy = sp[1] end
    return room(r[2], sp and sp[2] or nil)
  end
  model(c)
end
fus.command("start"); run(120)
respond, PURSUE.raichi = model, raichi
s = table.concat(sent, "|")
ok(s:find("^pursue raichi|d|e|s|k frieza|shut valve|n|w|u|e|s|k hatchiyack|jam generator|jam generator|get all") ~= nil and fus.stage == "report",
   "resumed in the tower: down to the fourth valve, Frieza, then up to Hatchiyack (stage: " .. fus.stage .. ")")
fus.stop(true)

-- Capsule 211 picked up while fus wasn't running (you were off doing other quests)
fus.command("stage", "bench")
LOG = ""
fus.line("Bulma holds up a capsule with 211 painted on it in her father's small neat hand.")
ok(fus.stage == "birds" and LOG:find("Bulma handed over Capsule 211", 1, true), "Capsule 211 seen with fus stopped: on to birds (stage: " .. fus.stage .. ")")

local function from(stage) for i, m in ipairs(moves) do if m.stage == stage then cursor = i - 1; return end end end
local function only(stage, wrap) respond = function(c) if fus.stage == stage then (wrap or model)(c) end end end

-- the drill: "Again: <call>" gets the call again; "Three misses." means drill again (AutoQuest's lines)
fus.command("stage", "hangar"); from("hangar")
sent, LOG = {}, ""
local again, calls = false, 0
only("hangar", function(c)
  if drill and c ~= "drill" then
    calls = calls + 1
    if calls == 1 then say("Again: " .. c); return end
    if calls == 4 then say("Three misses."); drill = nil; return end
  end
  model(c)
end)
fus.command("start"); run(60)
respond = model
s = table.concat(sent, "|")
ok(select(2, s:gsub("drill", "")) == 2 and s:find("drill|step left|step left|step left|step right|drill|step left", 1, true) and fus.stage == "done",
   "drill: the call again after 'Again:', a new drill after 'Three misses.' (stage: " .. fus.stage .. ")")
fus.stop(true)

-- King Kai's steps one at a time, each after his answer; "Again:" and "Three misses." (AutoQuest's lines)
fus.command("stage", "kaikai")
sent, LOG, itFails, calls = {}, "", 0, 0
only("kaikai", function(c)
  if kai then
    calls = calls + 1
    if calls == 2 then say("Again: " .. c); return end
    if calls == 4 then say("Three misses."); kai = nil; return end
  end
  model(c)
end)
fus.command("start"); run(60)
respond = model
s = table.concat(sent, "|")
ok(s:find("laugh|s|n|point|point|point|step left|s|n|point|point|step left|swing", 1, true) and fus.stage == "gravity",
   "King Kai: one step per answer, the step again after 'Again:', out and back in after 'Three misses.' (stage: " .. fus.stage .. ")")
fus.stop(true)

-- the capsule's air runs out in the tower: back down to the door, a spare from Dr. Briefs, throw, climb back
fus.command("stage", "tower")
sent, LOG = {}, ""
fus.airUntil = now - 1
local script = {   -- command -> room it brings you to (the climb back up is the same as the first time)
  { "pursue raichi", "Tower Stairwell, First Floor" },
  { "e", "Gassed Offices" }, { "n", "Upper Stairs, First Floor" }, { "w", "Gassed Offices" }, { "w", "Valve Room, First Floor" },
  { "e", "Gassed Offices" }, { "e", "Upper Stairs, First Floor" }, { "s", "Gassed Offices" }, { "w", "Tower Stairwell, First Floor" },
  { "d", "Tongari Tower Lobby" }, { "s", "Tongari Square" }, { "throw 211 n" }, { "pursue dr briefs", "Dr. Briefs' Laboratory" },
  { "say capsule" }, { "pursue raichi", "Tongari Square" }, { "throw 211 n" }, { "n", "Tongari Tower Lobby" },
  { "u", "Tower Stairwell, First Floor" }, { "e", "Gassed Offices" }, { "n", "Upper Stairs, First Floor" }, { "w", "Gassed Offices" },
  { "w", "Valve Room, First Floor" }, { "shut valve" },   -- (no ghost here: he was beaten before the stop)
}
local si, throws = 0, 0
respond = function(c)
  if si >= #script then return end
  si = si + 1
  local want = script[si]
  assert(c == want[1], "air: step " .. si .. ": sent " .. c .. ", wanted " .. want[1])
  if c == "throw 211 n" then
    throws = throws + 1
    if throws == 1 then say("You do not have that.") else say("You thumb the button and throw. The capsule pops into a cloud of clean, cold air.") end
    return
  end
  if c == "say capsule" then say("Dr. Briefs hands you a fresh Capsule 211."); return end
  if c == "shut valve" then return end
  room(want[2])
  if c == "pursue raichi" then say("Your path is blocked. You lose the trail.")
  elseif c:find("^pursue") then say("You have successfully tracked down someone!") end
end
fus.command("start"); run(120)
respond = model
ok(si == #script and fus.airUntil and fus.airUntil > now + 1600,
   "out of clean air: walked back down, got a spare Capsule 211, threw it, climbed back to the valve (" .. si .. " of " .. #script .. ")")
fus.stop(true)

-- the foreman is off shift (no key card for the lift): wait, fight him, then down (AutoQuest's lines)
fus.command("stage", "factory"); from("factory")
sent, LOG = {}, ""
local offshift
only("factory", function(c)
  if c == "d" and here == "Warehouse Bay 9" and not offshift then
    offshift = now
    say("The freight lift will not move without a key card. He is back in Bay 9 within twenty minutes.")
    tempTimer(590, function() enemy = "foreman" end)
    return
  end
  model(c)
end)
fus.command("start"); run(700)
respond = model
s = table.concat(sent, "|")
ok(offshift and s:find("k foreman|d|k foreman|d|s", 1, true) and LOG:find("Trying again in 600s", 1, true),
   "the foreman off shift: waits 10 minutes, fights him, takes the lift down")
fus.stop(true)

-- re-running the androids stage when they are already beaten: skip the fight
fus.command("stage", "androids"); from("androids")
sent, LOG = {}, ""
only("androids", function(c)
  if c == "pull breaker" then say("Gero's androids are already scrap on your file."); return end
  model(c)
end)
fus.command("start"); run(30)
respond = model
s = table.concat(sent, "|")
ok(not s:find("k android", 1, true) and fus.stage == "doberman", "androids already scrap: no fight, on to doberman (stage: " .. fus.stage .. ")")
fus.stop(true)

-- the earpiece is lost: Goku's recording again, then the stage again
fus.command("stage", "hangar")
sent, LOG = {}, ""
local lost = false
respond = function(c)
  if fus.stage ~= "hangar" then return end
  if c == "pursue bulma" then
    room("Bulma's Workshop")
    if not lost then lost = true; say("Bulma says, 'You lost my earpiece? Dad has the recording, it had a spare taped under it.'") end
    say("You have successfully tracked down Bulma!"); prompt(); return
  end
  if c == "pursue dr briefs" then room("Dr. Briefs' Laboratory"); say("You have successfully tracked down Dr. Briefs!"); prompt(); return end
  if c == "e" and here == "Dr. Briefs' Laboratory" then return room("Capsule Corp West Gallery") end
  if c == "n" and here == "Capsule Corp West Gallery" then return room("Blueprint Archive") end
  if c == "watch recording" then say("A small capsule earpiece is taped under the screen. The recording cuts out."); return end
end
fus.command("start"); run(30)
respond = model
s = table.concat(sent, "|")
ok(s:find("^pursue bulma|pursue dr briefs|e|n|watch recording|pursue bulma") ~= nil, "earpiece lost: watch recording, then the hangar stage again")
fus.stop(true)

-- after the dance: Bulma saw it fused, so split up and walk in on your own
fus.command("stage", "done")
sent, LOG = {}, ""
fus.line("Bulma shrieks, 'It WORKS. Look at you! Walk in on your own and I will settle up.'")
ok(fus.stage == "settle" and LOG:find("split the fusion", 1, true), "It WORKS seen: on to settle (stage: " .. fus.stage .. ")")
respond = function(c)
  if c == "pursue bulma" then PURSUE.bulma(); prompt(); return end
  if c == "e" then return room("Capsule Corp Residence Hall") end
  if c == "w" then return room("Bulma's Workshop") end
end
fus.command("start"); run(30)
respond = model
ok(table.concat(sent, "|") == "pursue bulma|e|w" and next(timers) == nil, "settle: pursue Bulma, walk out and back in on your own")

-- stop and resume
fus.command("stage", "archive")
respond = function(c) if c == "pursue dr briefs" then say("You can't seem to sense Dr. Briefs's ki from here.") end end
LOG = ""
fus.command("start"); run(5)
ok(LOG:find("Can't find dr briefs", 1, true) and fus.stage == "archive" and next(timers) == nil, "a failed pursue stops and keeps the stage")
fus.command("stage", "nope")
ok(LOG:find("No stage 'nope'", 1, true), "unknown stage refused")
print("\nfus: ALL PASSED")
