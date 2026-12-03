-- SacredKai: the Trial of Resonance in the Sacred World of the Kais. Type `skai help`.
-- From the Guardian of Resonance: says yes, walks the seven spirits for their hints, sweeps the
-- seven crystals for their colours, then touches them in the hinted order inside the 90 seconds.
-- Every room in the trial is called "Trial of Resonance", so the walk counts moves on a grid of
-- the trial (from the game's map) instead of reading room names.
skai = skai or {}
local K = skai

K.touch = K.touch or "touch crystal"  -- sent in each crystal's room; {color} becomes the colour
local FILE = (type(getMudletHomeDir) == "function" and getMudletHomeDir() or ".") .. "/sacredkai.lua"

local function info(color, msg) cecho("\n<" .. color .. ">[skai] " .. msg .. "\n") end
local function save()
  if type(table.save) == "function" then pcall(table.save, FILE, { touch = K.touch, place = K.place }) end
end
do
  local t = {}
  if type(table.load) == "function" and io.open(FILE) then pcall(table.load, FILE, t) end
  if t.touch then K.touch = t.touch end
  -- an older build guessed these and may have saved one
  local guesses = { ["place {item}"] = true, ["offer {item}"] = true, ["drop {item}"] = true }
  if t.place and not guesses[t.place] then K.place = t.place end
end

-- ---------------------------------------------------------------- the trial's grid
-- x east, y north. The room west of the Guardian is (0,0). Spirits south of it, crystals north.
--   crystals:  golden(-1,4) jade(0,4) light(1,4)     (colours as first seen; they are re-read)
--              violet(-1,3) azure(0,3) amber(1,3)
--                           crimson(0,2)
--                           (0,1)
--   Guardian (1,0)  <-      (0,0)
--                           (0,-1)
--                           spirit(0,-2)
--   spirits:   (-1,-3) (0,-3) (1,-3)
--              (-1,-4) (0,-4) (1,-4)
local EXITS = {
  ["1,0"] = "w",
  ["0,0"] = "nes",  ["0,-1"] = "ns", ["0,-2"] = "ns",
  ["0,-3"] = "nesw", ["-1,-3"] = "es", ["1,-3"] = "sw",
  ["-1,-4"] = "ne", ["0,-4"] = "new", ["1,-4"] = "nw",
  ["0,1"] = "ns", ["0,2"] = "ns", ["0,3"] = "nesw",
  ["-1,3"] = "ne", ["-1,4"] = "es", ["0,4"] = "esw", ["1,4"] = "sw", ["1,3"] = "nw",
}
local STEP = { n = { 0, 1 }, s = { 0, -1 }, e = { 1, 0 }, w = { -1, 0 } }
local function key(x, y) return x .. "," .. y end
local function cell(k) local x, y = k:match("^(-?%d+),(-?%d+)$"); return tonumber(x), tonumber(y) end
K.EXITS = EXITS

-- shortest list of moves from a to b
function K.path(a, b, map)
  map = map or EXITS
  if a == b then return {} end
  local prev, queue = { [a] = false }, { a }
  while #queue > 0 do
    local k = table.remove(queue, 1)
    local x, y = cell(k)
    for d in (map[k] or ""):gmatch("%a") do
      local nk = key(x + STEP[d][1], y + STEP[d][2])
      if map[nk] and prev[nk] == nil then
        prev[nk] = { k, d }
        if nk == b then
          local moves, at = {}, b
          while prev[at] do table.insert(moves, 1, prev[at][2]); at = prev[at][1] end
          return moves
        end
        queue[#queue + 1] = nk
      end
    end
  end
end

K.SPIRITS = { "0,-2", "0,-3", "-1,-3", "-1,-4", "0,-4", "1,-4", "1,-3" }
K.CRYSTALS = { "0,2", "0,3", "-1,3", "-1,4", "0,4", "1,4", "1,3" }

-- ---------------------------------------------------------------- Trial of Conviction
-- Its Guardian is at (0,0), east end of the Cavern of Resolve corridor. A cross: the pedestals
-- sit at its four ends, the West Pedestal right next to the Guardian. Relics as first seen:
-- Sacred Sword (4,0), Mystic Orb (3,-5), Ancient Shield (7,2), Divine Crown (7,-2).
K.CONVICTION = {
  ["0,0"] = "e", ["1,0"] = "ew", ["2,0"] = "nesw", ["2,1"] = "s", ["2,-1"] = "n", ["3,0"] = "ew",
  ["4,0"] = "nesw", ["5,0"] = "ew", ["6,0"] = "nesw", ["7,0"] = "w",
  ["4,1"] = "ns", ["4,2"] = "ns", ["4,3"] = "ns", ["4,4"] = "ns", ["4,5"] = "nesw", ["4,6"] = "s",
  ["3,5"] = "ew", ["2,5"] = "ne", ["2,6"] = "s", ["5,5"] = "ew", ["6,5"] = "nw", ["6,6"] = "s",
  ["4,-1"] = "ns", ["4,-2"] = "ns", ["4,-3"] = "ns", ["4,-4"] = "ns", ["4,-5"] = "nesw", ["4,-6"] = "n",
  ["3,-5"] = "ew", ["2,-5"] = "es", ["2,-6"] = "n", ["5,-5"] = "ew", ["6,-5"] = "sw", ["6,-6"] = "n",
  ["6,1"] = "ns", ["6,2"] = "es", ["7,2"] = "w", ["6,-1"] = "ns", ["6,-2"] = "ne", ["7,-2"] = "w",
}
K.PEDESTALS = { north = "4,6", south = "4,-6", east = "7,0", west = "1,0" }
-- where relics have been seen; they move between runs, and every room is looked at if need be
K.RELIC_SPOTS = { "4,0", "2,1", "3,-5", "7,2", "7,-2" }
-- How a relic goes on a pedestal. {item} becomes e.g. "3.sword": you may carry other swords
-- ("put sword pedestal" offered a Spirit Sword: "The pedestal rejects this offering!"), so
-- `locate sword` first and use the Sacred Sword's number from its list ("#3. the Sacred Sword").
K.PLACE_DEFAULT = "put {item} pedestal"
K.place = K.place or K.PLACE_DEFAULT
-- an older build guessed these; reinstalling keeps the old value in memory, so drop it here too
if K.place == "place {item}" or K.place == "offer {item}" or K.place == "drop {item}" then K.place = K.PLACE_DEFAULT end

-- 'As you touch the Sacred Sword, whispers echo: "North... the blade points north..."'
-- 'The Mystic Orb pulses with energy: "Eastern alignment..."' -> "Mystic Orb", "east"
function K.relicHint(l)
  local quote = l:match(': "(.+)"$')
  if not quote then return end
  local name = l:match("^As you touch the (.-),") or l:match("^The (%u%a+ %u%a+) ")
  if not name then return end
  local q = quote:lower()
  for _, d in ipairs({ "north", "south", "east", "west" }) do
    if q:find(d, 1, true) then return name, d end
  end
  return name, nil
end
-- "The Sacred Sword rests here, gleaming in the light." -> "Sacred Sword"
function K.relicHere(l) return l:match("^The (%u%a+ %u%a+) %a+ here, ") end
local function itemWord(name) return name:match("(%a+)$"):lower() end

-- ---------------------------------------------------------------- the hints
-- "an ethereal spirit says, 'After the first, seek the crimson crystal.'" -> 2
-- Checked in this order: "after the first" before "first", "beyond the middle" before "midway".
local ORDINALS = {
  { "after the first", 2 }, { "second", 2 },
  { "beyond the middle", 5 }, { "fifth", 5 },
  { "near the end", 6 }, { "sixth", 6 }, { "before the last", 6 }, { "before the final", 6 },
  { "first", 1 }, { "third", 3 }, { "midway", 4 }, { "middle", 4 }, { "fourth", 4 },
  { "final", 7 }, { "last", 7 }, { "seventh", 7 },
}
function K.hintPlace(text)
  local t = text:lower()
  for _, o in ipairs(ORDINALS) do if t:find(o[1], 1, true) then return o[2] end end
end

-- the colour a hint names, out of the colours the crystals showed ({ [cell] = colour })
local function colorIn(text, colors)
  local t = text:lower()
  for _, c in pairs(colors) do
    if t:find("%f[%a]" .. c:lower() .. "%f[%A]") then return c end
  end
end

-- the order to touch: { color, ... } or nil and what's missing
function K.order(hints, colors)
  local order, used = {}, {}
  for place = 1, 7 do
    local h = hints[place]
    local c = h and colorIn(h, colors)
    if c then order[place] = c; used[c] = true end
  end
  local missing = {}
  for place = 1, 7 do if not order[place] then missing[#missing + 1] = place end end
  if #missing == 1 then  -- one hint short: it's the one colour left
    local left = {}
    for _, c in pairs(colors) do if not used[c] then left[#left + 1] = c end end
    if #left == 1 then order[missing[1]] = left[1]; missing = {} end
  end
  if #missing > 0 then return nil, missing end
  return order
end

-- ---------------------------------------------------------------- the run
local run = {}
K.run = function() return run end
local function setTimer(secs, fn)
  if run.timer then killTimer(run.timer) end
  run.timer = tempTimer(secs, function() run.timer = nil; if run.active then fn() end end)
end

function K.stop(quiet)
  local was = run.active
  if run.timer then killTimer(run.timer) end
  run = {}
  if was and not quiet then info("yellow", "Stopped") end
end
local function fail(msg) K.stop(true); info("red", msg .. " - stopped") end

local visit, sweep, touchAll

-- walk the moves to `target`, then call done()
local function walkTo(target, done)
  run.moves, run.target, run.done = K.path(run.at, target, run.map), target, done
  if not run.moves then return fail("No way from " .. run.at .. " to " .. target) end
  run.stage = "walk"
  local function nextMove()
    if #run.moves == 0 then return run.done() end
    local d = table.remove(run.moves, 1)
    local x, y = cell(run.at)
    run.going, run.lastMove = key(x + STEP[d][1], y + STEP[d][2]), d
    send(d, false)
    setTimer(10, function() fail("No answer to the move " .. d) end)
  end
  run.nextMove = nextMove
  nextMove()
end

-- the spirits, one after another (their hints are read off every line)
visit = function(i)
  i = i or 1
  if i > #K.SPIRITS then return sweep(1) end
  if run.hints and run.hints.count == 7 then return sweep(1) end
  walkTo(K.SPIRITS[i], function() visit(i + 1) end)
end

-- the crystals: walk them all once to read their colours, then touch in order
sweep = function(i)
  if i > #K.CRYSTALS then return touchAll() end
  walkTo(K.CRYSTALS[i], function() sweep(i + 1) end)
end

touchAll = function()
  local order, missing = K.order(run.hints, run.colors)
  if not order then
    local seen = {}
    for _, c in pairs(run.colors) do seen[#seen + 1] = c end
    return fail("No hint for step " .. table.concat(missing, ", ") .. " (crystals seen: " .. table.concat(seen, ", ") .. ")")
  end
  info("cyan", "Order: " .. table.concat(order, ", "))
  local where = {}
  for k, c in pairs(run.colors) do where[c] = k end
  local i = 0
  local function nextCrystal()
    i = i + 1
    if i > #order then
      run.stage = "after"
      setTimer(10, function() fail("All seven touched but the crystals didn't resonate (paste me the log)") end)
      return
    end
    local c = order[i]
    walkTo(where[c], function()
      run.stage = "touch"
      send((K.touch:gsub("{color}", c)), false)
      setTimer(0.5, nextCrystal)
    end)
  end
  nextCrystal()
end

-- ---------------------------------------------------------------- Conviction run
-- Always heads for the nearest useful room: a relic seen and not picked up, a pedestal for a
-- relic in hand, or (while relics are missing) a room not looked at yet.
local convict, place, place2
local function placedCount()
  local n = 0
  for _, r in pairs(run.relics) do if r.placed then n = n + 1 end end
  return n
end
local function targets()
  local list, found = {}, 0
  for name, r in pairs(run.relics) do
    found = found + 1
    if r.placed then -- nothing
    elseif r.held and r.dir then list[#list + 1] = { cell = K.PEDESTALS[r.dir], relic = name }
    elseif not r.held and r.at then list[#list + 1] = { cell = r.at } end
  end
  if found < 4 then
    for _, c in ipairs(K.RELIC_SPOTS) do if not run.visited[c] then list[#list + 1] = { cell = c } end end
    if #list == 0 then  -- not where they were last time: look everywhere
      for c in pairs(K.CONVICTION) do if not run.visited[c] then list[#list + 1] = { cell = c } end end
    end
  end
  return list
end

convict = function()
  -- "All four relics resonate! Return to the Guardian of Conviction before time runs out."
  if placedCount() == 4 then
    info("green", "All four relics placed: back to the Guardian")
    walkTo("0,0", function()
      run.stage = "after"
      info("green", "At the Guardian of Conviction (paste me what he says)")
      setTimer(15, function() K.stop(true) end)
    end)
    return
  end
  local best, bestLen
  for _, t in ipairs(targets()) do
    local p = K.path(run.at, t.cell, K.CONVICTION)
    if p and (not bestLen or #p < bestLen) then best, bestLen = t, #p end
  end
  if not best then return fail("Can't find all four relics") end
  walkTo(best.cell, function()
    run.visited[run.at] = true
    -- a relic for this pedestal?
    for name, r in pairs(run.relics) do
      if r.held and not r.placed and r.dir and K.PEDESTALS[r.dir] == run.at then return place(name) end
    end
    for _, r in pairs(run.relics) do
      if not r.held and r.at == run.at then
        run.stage = "get"
        send("get all", false)
        setTimer(2, convict)
        return
      end
    end
    convict()
  end)
end

place = function(name)
  run.stage, run.placing, run.index = "locate", name, nil
  send("locate " .. itemWord(name), false)
  setTimer(3, function() place2() end)  -- no list: try without a number
end

place2 = function()
  local name = run.placing
  local item = (run.index and (run.index .. ".") or "") .. itemWord(name)
  run.stage = "place"
  send((K.place:gsub("{item}", item)), false)
  setTimer(4, function() fail("No answer to placing the " .. name) end)
end

-- start from the Guardian's room; `yes` says yes to him first
function K.start(sayYes, trial)
  K.stop(true)
  trial = trial or K.trial or "resonance"
  if trial == "conviction" then
    run = { active = true, trial = trial, map = K.CONVICTION, at = "0,0", relics = {}, visited = { ["0,0"] = true } }
  else
    run = { active = true, trial = "resonance", map = EXITS, at = "1,0", hints = { count = 0 }, colors = {} }
  end
  local go = run.trial == "conviction" and convict or visit
  run.go = go
  info("green", "Trial of " .. (run.trial == "conviction" and "Conviction" or "Resonance") .. ": "
    .. (sayYes and "saying yes to the Guardian" or "the trial is on"))
  if not sayYes then return go(1) end
  run.stage = "yes"
  send("say yes", false)
  setTimer(8, function() fail("The Guardian didn't start the trial") end)
end

-- ---------------------------------------------------------------- every line
function K.line(l)
  if type(l) ~= "string" then return end
  -- which Guardian you're with: `skai start` does his trial
  local guardian = l:match("^Guardian of (%a+) ") or l:match("^%[BOSS%] The Guardian of (%a+) ")
  if guardian and (guardian == "Resonance" or guardian == "Conviction") and not run.active then
    K.trial = guardian:lower()
  end
  if not run.active then
    -- he asks before every trial: point at the command
    if l:find("^Guardian of %a+ asks, 'Are you ready to begin the trial%?'") then
      info("cyan", "skai start: says yes and does the trial for you")
    end
    return
  end
  if run.stage == "yes" then
    -- the barrier only lifts after his second line ("...Listen carefully!"); a moment later
    -- anyway in case that line changes
    if l:find("^Guardian of %a+ exclaims, 'Excellent! You have %d+ seconds") then
      setTimer(3, function() run.go(1) end)
    elseif l:find("^Guardian of Resonance exclaims, 'The spirit guardians will guide you")
      or l:find("^Guardian of Conviction exclaims, 'The relics will whisper") then
      run.stage = "go"
      if run.timer then killTimer(run.timer); run.timer = nil end
      run.go(1)
    end
    return
  end
  if run.trial == "conviction" then
    local seen = K.relicHere(l)
    if seen then
      run.relics[seen] = run.relics[seen] or {}
      if not run.relics[seen].held then run.relics[seen].at = run.at end
      return
    end
    local name, dir = K.relicHint(l)
    if name then
      run.relics[name] = run.relics[name] or {}
      run.relics[name].held, run.relics[name].dir = true, dir
      if dir then info("white", name .. " goes " .. dir) else info("yellow", name .. ": no direction in its hint") end
      return
    end
    local got = l:match("^You get the (.-)%.$")
    if got and run.relics[got] then run.relics[got].held = true; return end
    if run.stage == "locate" then
      -- "#3. the Sacred Sword" in `locate sword`'s list, which ends "Total items displayed: 3"
      local n, what = l:match("^#(%d+)%. (.+)$")
      if n and what:lower():find(run.placing:lower(), 1, true) then run.index = n; return end
      if l:find("^Total items displayed") then return place2() end
      return
    end
    if run.stage == "place" then
      -- "The pedestal glows brightly! This relic resonates perfectly!"
      -- "You put the Sacred Sword in a stone pedestal."
      if l:find("^The pedestal glows brightly") or l:find("^You put the .- in a stone pedestal") then
        if run.relics[run.placing].placed then return end
        run.relics[run.placing].placed = true
        info("white", run.placing .. " placed")
        if run.timer then killTimer(run.timer); run.timer = nil end
        tempTimer(0.5, function() if run.active and run.stage == "place" then convict() end end)
        return
      end
      if l:find("^The pedestal rejects this offering") then
        return fail("The " .. (run.relics[run.placing].dir or "?") .. " pedestal rejected the " .. run.placing .. " (paste me the log)")
      end
      -- the game's answers to a command it doesn't know: "Huh?!", "Sorry, can you repeat that?",
      -- "Stop mumbling...", "I can't understand your drunken mumbling!..."
      if l:find("^Huh") or l:find("^You don't") or l:find("^You can't") or l:find("%a+ what%?$")
        or l:find("^Sorry, can you repeat that") or l:find("^Stop mumbling") or l:find("^I can't understand") then
        if K.place ~= K.PLACE_DEFAULT then
          info("yellow", "'" .. K.place .. "' isn't understood: back to '" .. K.PLACE_DEFAULT .. "'")
          K.place = K.PLACE_DEFAULT; save()
          if run.timer then killTimer(run.timer); run.timer = nil end
          return place2()
        end
        return fail("'" .. K.place .. "' isn't how a relic goes on a pedestal: set it with `skai place <command>`")
      end
    end
  end
  -- "A mystical barrier blocks your path. The trial must be started first." then "Alas...":
  -- not open yet, try that move again
  if l:find("^A mystical barrier blocks your path") then run.barrier = true; return end
  -- "All crystals resonate in harmony! A Fragment of Resonance materializes in your hands!"
  -- Any move after that takes you out to the Cavern of Resolve corridor
  if l:find("^All crystals resonate in harmony") then
    local out = (EXITS[run.at] or "n"):sub(1, 1)
    K.stop(true)
    info("green", "Trial of Resonance done: Fragment of Resonance. Out to the corridor")
    tempTimer(1, function() send(out, false) end)
    return
  end
  local hint = l:match("^[Aa]n ethereal spirit says, '(.+)'$")
  if hint then
    local place = K.hintPlace(hint)
    if place and not run.hints[place] then
      run.hints[place] = hint
      run.hints.count = run.hints.count + 1
    end
    return
  end
  -- "A glowing jade crystal..." / "An glowing amber crystal..." (sic)
  local color = l:match("^An? glowing (%a+) crystal pulses with energy here%.$")
  if color then run.colors[run.at] = color:lower(); return end
  -- each room ends its exits list with this line: the move landed
  if l == "Obvious exits:" and run.stage == "walk" and run.going then
    run.at, run.going = run.going, nil
    if run.timer then killTimer(run.timer); run.timer = nil end
    -- the crystal or spirit lines come after the exits: move on a moment later
    tempTimer(0.3, function()
      if not (run.active and run.stage == "walk" and not run.going) then return end
      -- Conviction: a relic in a room on the way is picked up in passing
      if run.trial == "conviction" then
        for _, r in pairs(run.relics) do
          if not r.held and r.at == run.at then
            send("get all", false)
            run.going = "get"
            return tempTimer(1, function()
              if run.active and run.going == "get" then run.going = nil; run.nextMove() end
            end)
          end
        end
      end
      run.nextMove()
    end)
    return
  end
  if l:find("^Alas, you cannot go that way") then
    if run.barrier and run.going and run.lastMove and (run.barriers or 0) < 5 then
      run.barrier, run.going, run.barriers = nil, nil, (run.barriers or 0) + 1
      table.insert(run.moves, 1, run.lastMove)
      if run.timer then killTimer(run.timer); run.timer = nil end
      tempTimer(1, function() if run.active and run.stage == "walk" and not run.going then run.nextMove() end end)
      return
    end
    return fail("Couldn't move from " .. run.at .. " (the trial's map may have changed - paste me the log)")
  end
  if run.stage == "touch" and (l:find("^Huh") or l:find("^Touch what") or l:find("^You don't see")) then
    return fail("'" .. K.touch .. "' isn't how to touch a crystal: set it with `skai touch <command>`")
  end
end

-- ---------------------------------------------------------------- `skai` alias
function K.help()
  cecho("\n<cyan>Sacred Kai trials (skai):\n")
  local rows = {
    { "skai start", "At the Guardian of Resonance or Conviction: say yes and do his trial (now: " .. (K.trial or "resonance") .. ")" },
    { "skai start <trial>", "resonance or conviction, when it can't tell" },
    { "skai go", "Same, when you already said yes (still in his room)" },
    { "skai touch <cmd>", "How a crystal is touched (now: " .. K.touch .. "; {color} = its colour)" },
    { "skai place <cmd>", "How a relic goes on a pedestal (now: " .. K.place .. "; {item} = 3.sword...)" },
    { "skai stop", "Stop" },
    { "skai update", "Update SacredKai to the latest release" },
  }
  for _, h in ipairs(rows) do cecho(string.format("  <yellow>%-18s<white>%s\n", h[1], h[2])) end
end

function K.command(c, arg)
  local trial = arg and (arg:lower():match("^conv") and "conviction" or arg:lower():match("^reso") and "resonance") or nil
  if c == "start" then K.start(true, trial)
  elseif c == "go" then K.start(false, trial)
  elseif c == "place" and arg then K.place = arg; save(); info("white", "Place: " .. arg)
  elseif c == "touch" and arg then K.touch = arg; save(); info("white", "Touch: " .. arg)
  elseif c == "stop" then K.stop()
  else K.help() end
end
