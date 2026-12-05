-- Smoke test: drive fq through the quest with mocked Mudlet functions.
local sent, temps, timers, id, now = {}, {}, {}, 0, 0
function send(c) sent[#sent + 1] = c end
function cecho(s) LOG = (LOG or "") .. s end
function tempTrigger(t, f, n) id = id + 1; temps[id] = { t = t, f = f, n = n }; return id end
function tempRegexTrigger(p, f, n)
  local map = { ["^o-+o$"] = "^o%-+o$", ["^After searching around you managed to uncover (.+)!$"] = "^After searching around you managed to uncover (.+)!$",
               ["^#(\\d+)\\. (.+)$"] = "^#(%d+)%. (.+)$" }
  id = id + 1; temps[id] = { p = assert(map[p], p), f = f, n = n }; return id
end
function killTrigger(i) if i then temps[i] = nil end end
function tempTimer(d, f) id = id + 1; timers[id] = { at = now + d, f = f }; return id end
function killTimer(i) if i then timers[i] = nil end end
local function feed(text)
  for l in (text .. "\n"):gmatch("(.-)\n") do
    local ids = {}; for i in pairs(temps) do ids[#ids + 1] = i end; table.sort(ids)
    for _, i in ipairs(ids) do
      local t = temps[i]
      if t then
        local hit = t.t and l:find(t.t, 1, true) or (t.p and l:match(t.p))
        if hit then
          matches = { l }
          if t.p then for _, c in ipairs({ l:match(t.p) }) do matches[#matches + 1] = c end end
          if t.n then t.n = t.n - 1; if t.n <= 0 then temps[i] = nil end end
          t.f()
        end
      end
    end
  end
end
local function wait(s) now = now + s
  local due = {}
  for i, t in pairs(timers) do if t.at <= now then due[#due + 1] = i end end
  table.sort(due)
  for _, i in ipairs(due) do local t = timers[i]; if t then timers[i] = nil; t.f() end end end
local function expect(w) local g = table.concat(sent, " | "); sent = {}
  assert(g == w, "\n got: " .. g .. "\nwant: " .. w); print("OK  " .. (w == "" and "(nothing)" or w)) end
local SEP = "o------------------------------------------------------------o"
local function locate(kw, item)
  feed("Your scouter scans your inventory for '" .. kw .. "'...\n" .. SEP .. "\n" ..
       (item or "No matching items found in your inventory.") .. "\n" .. SEP)
end
local function locateCards()
  feed("Your scouter scans your inventory for 'card'...\n" .. SEP .. "\n#1. the Lucky Monkey Card Gloves (Tier 10) [Set] [Gear 5]\n" ..
       "#2. a Lucky M(*)nkey Casino VIP Card (Tier 6) [Gear 5]\n#3. Engine Module Access Card\n" .. SEP .. "\nTotal items displayed: 3")
end
local ENGINE, STEER, COMMS, POWER = "say kinitiras", "say dief", "say epikoin", "say exousia"   -- one password per hatch
local OPEN = "With the voice pattern confirmed, the hatch swings open."

dofile("packages/FriezaQuest/src/FriezaQuest.lua")
-- item check: dark matter missing -> not started, nothing fetched
fq.command("start"); expect("locate evermore")
locate("evermore", "an Evermore Fusion Cell"); expect("locate tufftech")
locate("tufftech", "a TuffTech x45 battery"); expect("locate matter")
locate("matter"); expect("locate premium")
locate("premium", "a premium circuit board"); expect("")
assert(not fq.active and LOG:find("Missing: lump of dark matter"))
-- all present -> started
fq.command("start"); locate("evermore", "an Evermore Fusion Cell"); locate("tufftech", "a TuffTech x45 battery")
locate("matter", "a lump of dark matter"); locate("premium", "a premium circuit board")
expect("locate evermore | locate tufftech | locate matter | locate premium")
assert(fq.active and fq.stage == "appule")
-- Appule in the south Airlock
fq.room("Airlock"); fq.exit("South", "Entrance to Frieza's Spaceship")
fq.appuleHere(); expect("ss appule")
fq.appuleDead(); expect("get caps | s")          -- no "e" into the sealed hatch
feed("The seals of the Hatch automatically release."); fq.sealReleased(); expect("e | " .. table.concat(fq.TO_CUI, " | "))
assert(fq.stage == "cuicui")
-- fq go from the Hatch walks to Cui Cui; from elsewhere it says where to go
fq.room("Hatch"); fq.command("go"); expect(table.concat(fq.TO_CUI, " | "))
fq.room("Port"); fq.command("run"); expect("")
-- Cui Cui
fq.gotPassword("6373"); fq.cuiDead(); wait(1)
expect("n | e | e | enter 6373")
feed("Vorrac enters a code into the computer."); expect("")
wait(2); expect("n | get all locker | locate battle")
feed("Your scouter scans your inventory for 'battle'...\n" .. SEP .. "\n#1. Paragus' Battle Acumen (Tier 10) [Set]\n" ..
     "#2. Frieza's Battle Armor\n" .. SEP .. "\nTotal items displayed: 2")
expect("wear 2.battle | s | w | n")
-- then the walk to the Engine Hatch: one move per room
feed("Obvious exits:"); wait(0.5); expect("n")
-- the card lying in a room on the way: search and pick it up there, then walk on
feed("Obvious exits:"); feed("Engine Module Access Card was carelessly left here. (hidden)"); fq.cardSpotted()
wait(0.5); expect("search")
feed("After searching around you managed to uncover Engine Module Access Card!"); expect("get card | n")
fq.gotCard(); assert(fq.haveCard)
for _ = 1, 40 do feed("Obvious exits:"); wait(0.5) end
expect(table.concat(fq.TO_ENGINE, " | ", 4))
fq.engineHatch(); expect("")               -- already holding the card: no trip downstairs
fq.engineerWantsCard(); expect("locate card"); locateCards(); expect("give 3.card engineer")
fq.haveCard = false; fq.cancel()
-- walking through the upper Engine Module rooms: search each one for the card
fq.run(fq.walkSteps({ "s", "n", "n", "w" })); expect("s")
fq.room("Starboard"); feed("Obvious exits:"); wait(0.5); expect("n")              -- not an Engine Module: no search
fq.room("Engine Module"); feed("Obvious exits:"); wait(0.5); expect("search")
feed("You search around the area, but fail to find anything."); expect("n")
fq.room("Engine Module"); feed("Obvious exits:"); wait(0.5); expect("search")
feed("After searching around you managed to uncover Engine Module Access Card!"); expect("get card | w")
fq.gotCard(); fq.room("Engine Hatch"); feed("Obvious exits:"); wait(0.5); expect("")
fq.engineHatch(); expect("")       -- found upstairs: no trip down
fq.haveCard = false; fq.cancel()
-- engine: fq go away from the Engine Hatch doesn't shout the passwords
fq.room("Port"); fq.command("go"); expect("")
fq.room("Gangway"); fq.exit("West", "Frieza's Spaceship: Elite Quarters"); fq.command("go"); expect("n"); fq.cancel()
fq.room("Engine Module"); fq.exit("West", "Frieza's Spaceship: Engine Hatch"); fq.command("go"); expect("w")
fq.leg = nil
-- Engine search
fq.engineHatch(); expect(ENGINE)
feed(OPEN); expect("d | search")
feed("You search around the area, but fail to find anything."); expect("s | search")
feed("After searching around you managed to uncover Engine Module Access Card!")
expect("get card | n | " .. ENGINE)
feed(OPEN); expect("u")
fq.engineHatch(); expect("")       -- repeated room line ignored
fq.engineerWantsCard(); locateCards(); expect("locate card | give 3.card engineer")
fq.gotUniform(); expect("locate uniform")
feed("Your scouter scans your inventory for 'uniform'...\n" .. SEP .. "\n#1. An Engineer's Uniform\n" .. SEP .. "\nTotal items displayed: 1")
expect("wear 1.uniform | pursue steering")
-- Steering: no clan, straight down
fq.arrived("Steering Specialist"); expect("s | e")
fq.technicianAsks(); expect(STEER)
feed(OPEN); expect("d | s | e | repair")
fq.steeringOnline(); expect("w | n | " .. STEER); feed(OPEN); expect("u")
fq.steeringDone(); expect("w")
for _ = 1, 30 do feed("Obvious exits:"); wait(0.5) end
expect(table.concat(fq.TO_REJUV, " | ", 2))
fq.dyingMan(); fq.dodoriaNamed(); expect("say revenge")
wait(5); expect("pursue dodoria")                     -- waits for him to spawn
fq.noKi(); expect(""); wait(5); expect("pursue dodoria")   -- not there yet: retry
fq.noKi(); wait(5); expect("pursue dodoria")
fq.dodoriaHere(); expect("ss dodoria")
fq.room("Dodoria's Personal Room"); fq.dodoriaDead(); wait(1); expect("s")
for _ = 1, 30 do feed("Obvious exits:"); wait(0.5) end
expect(table.concat(fq.DODORIA_TO_REJUV, " | ", 2))
fq.avenged(); expect("pursue communications")
fq.arrived("Communications Specialist"); expect("n | e | " .. COMMS); feed(OPEN); expect("d | s | e")
fq.officerAsks(); expect("give dying comm")
fq.needPower(); expect("w | n | " .. COMMS); feed(OPEN); expect("u | pursue power")
fq.room("Power Module"); fq.exit("North", "Frieza's Spaceship: Power Module")
fq.arrived("Power Specialist"); expect("s | w | " .. POWER); feed(OPEN); expect("d | n | e")
fq.powerDone(); expect("w | s | " .. POWER); feed(OPEN); expect("u | pursue communications")
fq.arrived("Communications Specialist"); expect("n | e | " .. COMMS); feed(OPEN); expect("d | s | e")
fq.officerAsks(); expect("give crum comm")
fq.zarbonAlerted(); expect(""); assert(fq.stage == "zarbon"); wait(1); expect("w")
for _ = 1, 4 do fq.zarbonAsks() end; expect("say surrender | say surrender | say surrender | say surrender")
fq.zarbonHere(); expect("")   -- seen in the Communications Module: no attack yet
fq.duplicates(); expect(""); fq.zarbonHere(); expect("ss zarbon"); fq.zarbonHere(); expect("")
fq.zarbonDead(); expect("get all | d")
fq.room("Communications Module"); fq.exit("West", "Frieza's Spaceship: Communications Module"); fq.command("go"); expect("w")
fq.bridgeCard(); assert(fq.stage == "bridge"); expect(""); wait(1)
expect(table.concat(fq.TAIKO_TO_HATCH, " | ") .. " | " .. table.concat(fq.TO_BRIDGE, " | ") .. " | swipe")  -- all at once
feed("Biometrics required."); expect("biometrics")
fq.bridgeOpen(); assert(fq.stage == "guldo" and fq.active); expect("")
-- Guldo's Chamber: say rock until moved to the Bridge (lines from AutoQuest, unconfirmed)
fq.room("Guldo's Chamber"); expect(""); wait(1); expect("say rock")
fq.room("Guldo's Chamber"); wait(1); expect("")          -- the room shown again: no second round
fq.guldoAgain(false); wait(1); expect("say rock")        -- "we tied!"
fq.guldoAgain(true); wait(1); expect(""); wait(2); expect("say rock")   -- "You lose!": waits 3s
-- won: the Bridge, with Captain Ginyu absent: Burter, Recoome, Jeice in that order
fq.room("Bridge"); assert(fq.stage == "ginyu")
fq.ginyuSeen("jeice"); fq.ginyuSeen("burter"); fq.ginyuSeen("recoome"); wait(1); expect("ss burter")
fq.ginyuDead("burter"); wait(2); expect("look")
fq.room("Bridge"); fq.ginyuSeen("jeice"); fq.ginyuSeen("recoome"); wait(1); expect("ss recoome")
fq.ginyuDead("recoome"); wait(2); expect("look")
fq.room("Bridge"); fq.ginyuSeen("jeice"); wait(1); expect("ss jeice")
fq.ginyuDead("jeice"); wait(2); expect("look")
fq.room("Bridge"); fq.ginyuSeen("ginyu"); wait(1); expect("ss ginyu")
fq.ginyuDead("ginyu"); wait(2); expect("look")
fq.room("Bridge"); wait(1); expect("enter bridgedeck"); assert(fq.stage == "frieza")
-- Bridge Deck: pursue Frieza, kill all three forms
fq.room("Bridge Deck"); wait(1.5); expect("pursue frieza")
fq.friezaHere(1); expect("ss frieza"); fq.arrived("Frieza"); expect("")   -- already attacking
fq.friezaDead(); wait(2); expect("look")
fq.friezaHere(2); expect("ss frieza"); wait(4); assert(fq.stage == "frieza")   -- the next form showed up
fq.friezaHere(3); expect("")                    -- transformed mid-fight: still the same fight
fq.friezaDead(); expect(""); assert(fq.stage == "cooler")   -- the final form: done at once
-- Cooler: pursue, retry while he isn't on Namek yet, fight him and his adds
wait(3); expect("pursue cooler")
fq.noKi(); expect(""); wait(20); expect("pursue cooler")
fq.arrived("Cooler"); fq.coolerHere(); expect("ss cooler"); fq.coolerHere(); expect("")
fq.coolerAdd("neiz"); expect("target neiz"); fq.coolerAdd("bigete"); expect("ss bigete")
fq.coolerDead(); assert(fq.stage == "done" and not fq.active)
-- Frieza with no third form seen: dies, nothing shows on the look -> done
fq.active = true; fq.setStage("frieza")
fq.friezaHere(1); expect("ss frieza"); fq.friezaDead(); wait(2); expect("look"); wait(4)
assert(fq.stage == "cooler"); fq.command("stop"); wait(5); expect("")      -- stop cancels the Cooler pursue
-- Captain Ginyu already there: him first; the others only if they're still around
fq.active = true; fq.setStage("ginyu")
fq.room("Bridge"); fq.ginyuSeen("burter"); fq.ginyuSeen("ginyu"); wait(1); expect("ss ginyu")
fq.command("stop")
-- `fq continue off`: the Bridge is the end, as before
fq.command("continue", "off"); fq.active = true; fq.setStage("bridge")
fq.bridgeOpen(); assert(fq.stage == "done" and not fq.active)
fq.command("continue", "on"); assert(fq.continueAfterBridge)
-- fq go in the new stages
fq.active = true; fq.setStage("guldo"); fq.command("go"); expect("say rock")
fq.setStage("frieza"); fq.room("Bridge"); fq.command("go"); expect("enter bridgedeck")
fq.setStage("cooler"); fq.room("Port"); fq.command("go"); expect("pursue cooler"); fq.pursuing = nil
fq.active = true; fq.stage = "bridge"
fq.room("Hatch"); fq.command("go"); expect(table.concat(fq.TO_BRIDGE, " | ") .. " | swipe"); fq.cancel()
fq.room("Gangway"); fq.exit("North", "Frieza's Spaceship: Gangway"); fq.command("go"); expect("swipe"); fq.cancel()
-- Bridge busy: wait and swipe again; purging waits twice as long; not a match stops
fq.bridgeBusy("occupied"); wait(29); expect(""); wait(1); expect("swipe")
feed("Biometrics required."); expect("biometrics")
fq.bridgeBusy("purging"); wait(30); expect(""); wait(30); expect("swipe"); fq.cancel()
fq.bridgeNoMatch(); assert(not fq.active)

-- ---------------------------------------------------------------- branches
-- Engine search: something else uncovered is not the card: search the same room again
fq.active = true; fq.setStage("engine"); fq.haveCard = false
fq.searchForCard(function(back) send("found:" .. table.concat(back, ",")) end); expect("search")
feed("After searching around you managed to uncover a rusty bolt!"); expect("search")
feed("After searching around you managed to uncover Engine Module Access Card!"); expect("found:")
feed("After searching around you managed to uncover Engine Module Access Card!"); expect("")   -- triggers gone
-- ...and on the walk: a non-card find searches again instead of moving on
fq.cancel(); fq.run(fq.walkSteps({ "n", "w" })); expect("n")
fq.room("Engine Module"); feed("Obvious exits:"); wait(0.5); expect("search")
feed("After searching around you managed to uncover a rusty bolt!"); expect("search")
feed("After searching around you managed to uncover Engine Module Access Card!"); expect("get card | w")
fq.cancel()
-- Hatch: wrong password -> the other three, then through
fq.run(fq.hatch("d", "power")); expect(POWER)
feed("Incorrect password."); expect("say dief | say epikoin | say kinitiras")
feed("Incorrect password."); expect("")       -- only once
feed(OPEN); expect("d")
-- Hatch: no answer for 20s -> the others too
fq.run(fq.hatch("u", "comms")); expect(COMMS); wait(20); expect("say dief | say kinitiras | say exousia")
feed(OPEN); expect("u")
-- Wrong door code after Cui Cui
fq.setStage("cuicui"); fq.gotPassword("1111"); fq.cuiDead(); wait(1); expect("n | e | e | enter 1111")
fq.incorrectPassword(); assert(fq.stage == "cuicui" and fq.password == nil); wait(5); expect("")
fq.incorrectPassword(); expect("")
-- Steering: no fusion cell stops; no repairs needed retries `repair` after 30s
fq.setStage("steering"); fq.noCell(); assert(LOG:find("Evermore Fusion Cell %- get one"))
fq.noRepairs(); wait(29); expect(""); wait(1); expect("repair")
-- Dying man: "You must avenge me!" goes after Dodoria; "Go! Do this last thing" moves on
fq.setStage("revenge"); fq.avengeMe(); wait(5); expect("pursue dodoria")
fq.avengeMe(); wait(5); expect("")             -- already pursuing him
fq.pursuing = nil; fq.lastThing(); assert(fq.stage == "comms"); expect("pursue communications")
fq.lastThing(); expect("")
-- Zarbon busy: wait 30s, step west again (or surrender again in the Holding Room)
fq.setStage("zarbon"); fq.room("Communications Module")
fq.zarbonBusy(); wait(30); expect("w")
fq.room("Holding Room"); fq.zarbonBusy(); wait(30); expect("say surrender")
-- Zarbon "innocent": a card is missing, plead innocent, helper off
fq.zarbonInnocent(); expect("say innocent"); assert(not fq.active)
print("\nSMOKE TEST PASSED")
