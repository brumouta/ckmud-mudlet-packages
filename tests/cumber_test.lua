-- cumber: Rusk's containment assignment. Run from the repo root: lua tests/cumber_test.lua
local now, id, timers, inbox, sent = 0, 0, {}, {}, {}
local respond
local at = {}  -- when each command was first sent
function send(c) sent[#sent + 1] = c; at[c] = at[c] or now; if respond then respond(c) end end
function cecho(s) LOG = (LOG or "") .. s end
function tempTimer(d, f) id = id + 1; timers[id] = { at = now + d, f = f }; return id end
function killTimer(i) if i then timers[i] = nil end end
local function say(l) inbox[#inbox + 1] = l end
local function pump() while #inbox > 0 do cumber.line(table.remove(inbox, 1)) end end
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
dofile("packages/Cumber/src/Cumber.lua")

local n, w, e = cumber.parseCard("Card 3 calls for west 4 load units and east 15. The workshop rig has independent zero-to-five dials.")
ok(n == 3 and w == 4 and e == 15, "reads a card")
local wn, en = cumber.notches(4, 15)
ok(wn == 2 and en == 5, "card 3: west notch 2, east notch 5")
ok(cumber.notches(5, 12) == nil and cumber.notches(12, 3) == nil, "odd or too-big loads are refused")

-- a model of the containment level, exits and lines from the game log
local MAP = {
  ["Guard Withdrawal Post"] = { e = "Evacuation Stair", w = "First Restraint Gate" },
  ["Evacuation Stair"] = { w = "Guard Withdrawal Post", d = "Evacuation Landing" },
  ["Evacuation Landing"] = { e = "Containment Records", u = "Evacuation Stair" },
  ["Containment Records"] = { n = "Suppressor Issue Room", e = "Suppression Control", s = "Western Suppressor Chamber", w = "Evacuation Landing" },
  ["Western Suppressor Chamber"] = { n = "Containment Records", e = "Western Feed Gallery", s = "Western Coil Access" },
  ["Western Coil Access"] = { n = "Western Suppressor Chamber", s = "Western Isolation Switch" },
  ["Western Feed Gallery"] = { n = "Suppression Control", e = "Inner Guard Passage", w = "Western Suppressor Chamber" },
  ["Inner Guard Passage"] = { n = "Coolant Return Chamber", e = "Observation Stair", s = "Abandoned Guard Room", w = "Western Feed Gallery" },
  ["Observation Stair"] = { n = "Eastern Feed Gallery", e = "Eastern Coil Access", w = "Inner Guard Passage" },
  ["Eastern Coil Access"] = { n = "Eastern Suppressor Chamber", s = "Eastern Isolation Switch", w = "Observation Stair" },
  ["Eastern Suppressor Chamber"] = { s = "Eastern Coil Access", w = "Eastern Feed Gallery" },
  ["Eastern Feed Gallery"] = { e = "Eastern Suppressor Chamber", s = "Observation Stair", w = "Coolant Return Chamber" },
  ["Coolant Return Chamber"] = { n = "Southern Cooling Walk", e = "Eastern Feed Gallery", s = "Inner Guard Passage", w = "Suppression Control" },
  ["Southern Cooling Walk"] = { n = "Cooling Pump Station", s = "Coolant Return Chamber", w = "Cooling Ring Entrance" },
  ["Cooling Pump Station"] = { s = "Southern Cooling Walk", w = "Northern Cooling Walk" },
  ["Northern Cooling Walk"] = { e = "Cooling Pump Station", s = "Cooling Ring Entrance", w = "Restraint Workshop" },
  ["Restraint Workshop"] = { n = "Broken Restraint Store", e = "Northern Cooling Walk", s = "Suppressor Issue Room" },
  ["Suppressor Issue Room"] = { n = "Restraint Workshop", e = "Cooling Ring Entrance", s = "Containment Records" },
  ["Restraint Anchor South"] = { n = "Containment Floor" },
  ["Cumber's Confinement"] = { n = "Restraint Anchor South" },
}
local AT = {
  ["study containment"] = { "Containment Records", "The failures share a mistake: crews treated the west and east feeds as substitutes.", "The old containment records are not here." },
  ["read west plate"] = { "Western Coil Access", "The western service plate identifies the restraint circuit. On the workshop test coupler, each west notch supplies two load units.", "The western access plate is not here." },
  ["read east plate"] = { "Eastern Coil Access", "The eastern service plate identifies the aura circuit. On the workshop test coupler, each east notch supplies three load units.", "The eastern access plate is not here." },
  ["inspect cooling loop"] = { "Northern Cooling Walk", "The live cooling circuit is independent of both suppressor feeds.", "The northern cooling service point is not here." },
  ["vent coupler"] = { "Northern Cooling Walk", "You bleed the disconnected test hose into the catch basin until its inspection tube is clear.", "The protected venting point and catch basin are not here." },
}
local CARDS = { { 6, 12 }, { 10, 6 }, { 4, 15 } }
local here, card, dial, done, rivalOnce, flubOnce, paid, challenges
local RUSH = "Cumber's containment echo fixes his eyes on %s and lowers his shoulder. His rush will strike "
local function world(startCard, opts)
  opts = opts or {}
  here, card, dial, done, paid, challenges = "The dark expanse of space", startCard, {}, {}, false, 0
  rivalOnce, flubOnce = opts.rival, opts.flub
  respond = function(c)
    -- Cumber's end of the level (opts.fight: the rounds of the fight, one per `challenge`)
    if c == "pursue cumber" then
      if (opts.noKi or 0) > 0 then opts.noKi = opts.noKi - 1; say("You sense no ki."); return end
      say("You begin tracking Cumber's containment echo's ki..."); here = "Restraint Anchor South"; say(here)
      say("[RAID] Cumber's containment echo strains against the inner restraint field.")
      say("You have successfully tracked down Cumber's containment echo!"); return
    elseif c == "south" then
      if here ~= "Restraint Anchor South" then say("Alas, you cannot go that way..."); return end
      here = "Cumber's Confinement"; say(here); say("Status:  NoPortal")
      say("The containment restraint panel stands outside the inner restraint field.")
      if not (paid or opts.cleared) then say("The inner containment interlock requires the completed rehearsal."); here = "Containment Floor"; say(here)
      elseif (opts.shut or 0) > 0 then opts.shut = opts.shut - 1; say("Chief Rusk's interlock stays shut: the response team is resetting the field."); here = "Restraint Anchor South"; say(here) end
      return
    elseif c == "inspect restraints" then
      assert(here == "Cumber's Confinement", "inspect restraints outside the Confinement")
      say("The restraints hum around the echo. The north exit remains your retreat route."); return
    elseif c == "challenge" then
      assert(here == "Cumber's Confinement", "challenge outside the Confinement")
      challenges = challenges + 1
      say("You challenge Cumber's containment echo!")
      for _, ev in ipairs((opts.fight or {})[challenges] or {}) do
        tempTimer(ev[1], function() for i = 2, #ev do say(ev[i]) end end)
      end
      return
    elseif c == "flee" then
      assert(here == "Cumber's Confinement", "flee outside the Confinement")
      say("You flee head over heels."); here = "Restraint Anchor South"; say(here); return
    elseif c == "remove testcoupler" then say("You stop using a test coupler."); return
    end
    if c == "crecall" then here = "Galactic Federation HeadQuarters"; say(here)
    elseif c == "leave" then  -- already flying, as in the game log: no "You fly up into the air."
      assert(here == "Galactic Federation HeadQuarters", "leave outside the clan hall"); here = "space"
      say("Galactic Federation HeadQuarters"); say("Gravity: Vacuum    Regen: Normal"); say("You can 'land' here.")
    elseif c == "pursue rusk" then
      assert(here ~= "The dark expanse of space" or not opts.mustTravel, "pursue before going to space")
      if rivalOnce then rivalOnce = false; say("Turnip the Saiyan flies out of nowhere and attacks you!"); return end
      say("You begin tracking Chief Rusk's ki..."); here = "Guard Withdrawal Post"; say(here); say("You have successfully tracked down Chief Rusk!")
    elseif c == "de turnip" then say("Turnip the Saiyan is dead!  R.I.P.")
    elseif c == "say containment" then
      say("You say, 'containment'")
      if (opts.loose or 0) > 0 then opts.loose = opts.loose - 1; say("Chief Rusk says, 'Keep your kit loose. I cannot certify a coupler you are wearing.'")
      elseif opts.complete then say(opts.complete)
      elseif opts.briefed then say("Chief Rusk says, 'Bring me a coupler that has passed all three cards. A lost one can be reissued against your work record; a failed load test begins again at the first card.'")
      else say("Chief Rusk says, ''Study containment' in the records room. 'Read west plate' and 'read east plate' at their coil access walks.'") end
    elseif c == "say coupler" then
      say("You say, 'coupler'")
      if card > 3 or opts.signed or opts.signedOnLoad then paid = true; say("Chief Rusk says, 'Three load records, correctly reproduced without confusing the feeds. Here are 500,000 zenni and 40 tokens.'")
      else say("Chief Rusk says, 'Bring me a coupler that has passed all three cards.'") end
    elseif c == "look testcoupler" then
      if opts.signed then say("Three signed test cards certify the coupler. Take it to Chief Rusk."); return end
      if not done["study containment"] and card == 1 then say("'Study containment' in the records room before interpreting a quiet coil."); return end
      local k = CARDS[card]
      if k then say(string.format("Card %d calls for west %d load units and east %d. The workshop rig has independent zero-to-five dials.", card, k[1], k[2])) end
    elseif c:match("^calibrate (%a+) (%d)$") then
      local side, v = c:match("^calibrate (%a+) (%d)$")
      assert(here == "Restraint Workshop", "calibrate away from the rig")
      if flubOnce and card == 3 and side == "east" then v = "4"; flubOnce = false end  -- a slip: card 3 needs 5
      dial[side] = tonumber(v)
      say("You set the coupler's " .. side .. " dial to notch " .. v .. ". The rig remains unloaded until you 'loadtest coupler'.")
    elseif c == "loadtest coupler" then
      if opts.signedOnLoad then say("The three load cards are already signed."); return end
      if not (done["vent coupler"] or card > 1) then say("The test setup is not yet complete."); return end
      local k = CARDS[card]
      if not (dial.west and dial.east) then say("Set both dials deliberately before applying a test load."); return end
      local W, E = dial.west * 2, dial.east * 3
      dial = {}
      if W ~= k[1] and opts.releaseOnly or E ~= k[2] and opts.releaseOnly then
        say("The mismatched load is released safely. Begin again with card one."); card = 1; return
      end
      if W ~= k[1] or E ~= k[2] then
        say(string.format("The rig reads west %d against %d, east %d against %d. The mismatched load is released safely. Begin again with card one; the live coils were never connected to this test.", W, k[1], E, k[2]))
        card = 1; return
      end
      if card == 3 then card = 4; say("The third load card holds within both reference marks. You unload the rig and attach the completed test strip. Rusk can now certify the containment assignment.")
      else say("Both measured loads match card " .. card .. ". You unload the rig and turn to card " .. (card + 1) .. "; set both dials again against its separate references."); card = card + 1 end
    elseif AT[c] then
      local a = AT[c]
      if here == a[1] then done[c] = true; say(a[2]) else say(a[3]) end
    elseif MAP[here] and #c <= 1 then
      local to = MAP[here][c]
      if to then here = to; say(here); say("Status:  Normal") else say("Alas, you cannot go that way...") end
    end
  end
end

world(1, { rival = true, flub = true, mustTravel = true, briefed = true }); at = {}
here = "Somewhere on Earth"
LOG, sent = "", {}
cumber.command("start")
run(120)
local s = table.concat(sent, "|")
ok(s:find("^crecall|leave|pursue rusk"), "goes to space first: crecall, leave, then pursue")
ok(at["pursue rusk"] - at["leave"] <= 2 and at["look testcoupler"] - at["say containment"] <= 1,
   "no waiting out timeouts: pursues once in space, looks once Rusk answers")
ok(paid and here == "Guard Withdrawal Post", "assignment handed in to Rusk")
ok(done["study containment"] and done["read west plate"] and done["read east plate"] and done["inspect cooling loop"] and done["vent coupler"], "studied, read both plates, inspected and vented")
ok(s:find("pursue rusk|de turnip|pursue rusk|say containment|look testcoupler", 1, true), "rival on the pursue: fought, then Rusk pursued again")
ok(s:find("calibrate west 3|calibrate east 4|loadtest coupler|look testcoupler|calibrate west 5|calibrate east 2|loadtest coupler", 1, true), "cards 1 and 2 solved")
ok(select(2, s:gsub("calibrate west 3", "")) == 2 and select(2, s:gsub("calibrate east 4", "")) == 2, "a failed card 3 starts over at card 1")
ok(LOG:find("Load test failed", 1, true) and LOG:find("Containment assignment done", 1, true), "reports the retry and the reward")
ok(next(timers) == nil, "nothing left running")

-- coupler already on card 2: no prep, straight to the workshop (no travel)
cumber.command("travel", "off")
world(2)
LOG, sent = "", {}
cumber.command("start")
run(60)
ok(paid and not done["study containment"], "card 2 on the coupler: skips the prep")
ok(table.concat(sent, "|"):find("e|d|e|n|n|look testcoupler|calibrate west 5|calibrate east 2", 1, true), "walks straight to the rig")

-- a fresh coupler: look testcoupler says to study first, so the prep is done
world(1)
LOG, sent = "", {}
cumber.command("start")
run(120)
s = table.concat(sent, "|")
ok(paid and done["study containment"] and done["vent coupler"], "fresh coupler ('Study containment' first): does the prep, then the cards")
ok(select(2, s:gsub("say coupler", "")) == 1, "never asks Rusk for a coupler, only hands it in")

-- just the rig
world(1); here = "Restraint Workshop"; done["vent coupler"] = true; done["study containment"] = true
LOG, sent = "", {}
cumber.command("solve")
run(30)
ok(card == 4 and LOG:find("All three cards passed", 1, true), "cumber solve: all three cards at the rig")
cumber.command("stop")
ok(next(timers) == nil, "cumber stop cleans up")

cumber.command("travel", "crecall;leave")
-- can't find Rusk
respond = function(c) if c == "pursue rusk" then say("You sense no ki.") end end
LOG = ""
cumber.command("start"); run(15)
ok(LOG:find("Can't sense Rusk", 1, true) and next(timers) == nil, "no Rusk in range: says where to go and stops")

-- Rusk says it's already done: nothing more to do
cumber.command("travel", "off")
for _, line in ipairs({ "This work is complete. You can help again in about 23 minutes. Ask about 'containment' when the wait",
                        "Chief Rusk says, 'Your qualification remains on file. Nothing more is needed.'" }) do
  world(1, { complete = line }); here = "Guard Withdrawal Post"
  LOG, sent = "", {}
  cumber.command("start"); run(10)
  ok(not table.concat(sent, "|"):find("look testcoupler", 1, true) and LOG:find("already done", 1, true) and next(timers) == nil,
     "Rusk says it's done ('" .. line:sub(1, 22) .. "...'): stops, no coupler work")
end
ok(LOG:find("already done", 1, true) and not LOG:find("again in about", 1, true), "no wait time when Rusk gives none")

-- the coupler's cards are already signed: straight to the hand-in
world(1, { signed = true })
LOG, sent = "", {}
cumber.command("start"); run(15)
ok(paid and table.concat(sent, "|") == "pursue rusk|say containment|look testcoupler|say coupler", "signed coupler at Rusk: hands it in, no prep")
world(2, { signedOnLoad = true }); here = "Restraint Workshop"
LOG, sent = "", {}
cumber.command("solve"); run(30)
ok(paid and here == "Guard Withdrawal Post" and LOG:find("already signed", 1, true), "'already signed' at the rig: back to Rusk and hands in")

-- Rusk wants the coupler loose
world(2, { loose = 1, briefed = true })
LOG, sent = "", {}
cumber.command("start"); run(60)
ok(paid and table.concat(sent, "|"):find("say containment|remove testcoupler|say containment|look testcoupler", 1, true),
   "'Keep your kit loose': takes the coupler off, asks again, carries on")
world(2, { loose = 2 })
LOG, sent = "", {}
cumber.command("start"); run(15)
ok(not paid and LOG:find("loose in your inventory", 1, true) and next(timers) == nil, "still not loose after that: says so and stops")

-- the setup isn't done (studied, not vented): the prep again from the workshop
world(1); here = "Restraint Workshop"; done["study containment"] = true
LOG, sent = "", {}
cumber.command("solve"); run(90)
s = table.concat(sent, "|")
ok(s:find("loadtest coupler|s|s|study containment|s|s|read west plate", 1, true) and done["vent coupler"] and paid,
   "'test setup is not yet complete': walks back, does the prep, solves the cards")
-- not even studied: `look testcoupler` at the rig says so, same thing
world(1); here = "Restraint Workshop"
LOG, sent = "", {}
cumber.command("solve"); run(90)
ok(table.concat(sent, "|"):find("^look testcoupler|s|s|study containment") and paid, "cumber solve on an unstudied coupler: does the prep first")

-- a mismatch that only says the load is released: tried again
world(1, { flub = true, releaseOnly = true }); here = "Restraint Workshop"; done["vent coupler"] = true; done["study containment"] = true
LOG, sent = "", {}
cumber.command("solve"); run(60)
ok(paid and LOG:find("Load test failed", 1, true), "'mismatched load is released safely': counts as a failed test and retries")

-- the Cumber fight
MSDP = { Player = { name = "Testchar", BasePl = 10e9 } }
world(1); LOG, sent = "", {}
cumber.command("fight"); run(5)
ok(#sent == 0 and LOG:find("25 billion", 1, true), "cumber fight below 25 billion base PL: refuses")

MSDP.Player.BasePl = 30e9
local DEAD = { "Cumber's containment echo is dead!  R.I.P.", "You get Cumber's bitten chain link from the remains." }
world(1, { briefed = true, fight = {
  { { 3, RUSH:format("Testchar"), "that fighter in two rounds!" } },           -- aimed at us: flee
  { { 3, RUSH:format("Otherguy"), "that fighter in two rounds!" }, { 6, DEAD[1], DEAD[2] } },
} })
here = "Somewhere on Earth"
cumber.command("travel", "crecall;leave")
LOG, sent = "", {}
cumber.command("fight"); run(400)
s = table.concat(sent, "|")
ok(s:find("^crecall|leave|pursue cumber|south|crecall|leave|pursue rusk"), "not cleared: does Rusk's assignment first")
ok(paid and s:find("say coupler|pursue cumber|south|inspect restraints|challenge", 1, true), "then back to Cumber: in, inspects the restraints, challenges")
ok(select(2, s:gsub("flee", "")) == 1 and s:find("challenge|flee|south|challenge", 1, true), "flees the rush aimed at us, goes back in, challenges again")
ok(LOG:find("bitten chain link", 1, true) and next(timers) == nil, "Cumber dead: reports the trophy and stops")

-- already cleared; Rusk's interlock shut once and Cumber not up once: waits a minute each
cumber.command("travel", "off")
world(1, { cleared = true, shut = 1, noKi = 1, fight = { { { 3, DEAD[1] } } } })
here = "Somewhere"
LOG, sent, at = "", {}, {}
cumber.command("fight"); run(200)
s = table.concat(sent, "|")
ok(s == "pursue cumber|pursue cumber|south|pursue cumber|south|inspect restraints|challenge", "no ki, then the interlock shut: tries again each time")
ok(at["challenge"] - at["pursue cumber"] >= 120 and not LOG:find("bitten", 1, true) and next(timers) == nil, "waits a minute each time; no trophy, none reported")

MSDP.Player.BasePl = nil
world(1, { cleared = true, fight = { { { 3, DEAD[1] } } } })
LOG, sent = "", {}
cumber.command("fight"); run(30)
ok(LOG:find("Can't read your base PL", 1, true) and not paid and challenges == 1, "no base PL known: warns and fights anyway")
MSDP = nil
print("\ncumber: ALL PASSED")
