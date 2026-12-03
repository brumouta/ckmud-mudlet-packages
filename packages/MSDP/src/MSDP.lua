-- MSDP: the one place that talks MSDP to CKMud. Type `msdp` for the commands.
--
-- Other packages read the values from these tables (numbers already converted):
--   MSDP.Player   Pl MaxPl BasePl Ki MaxKi GK MaxGK Fatigue MaxFatigue Level Zenni Tokens
--                 EPoints Hitroll Damroll Armor MaxGravity UBS LBS DarkEnergy MaxDarkEnergy
--                 Hunger Thirst Rage ComboHistory Affects name race Tails BuffMastery
--                 HasAllDragonballs (true/false) LearnedSkills
--                 Stats.{STR,INT,WIS,SPD,CON}  BaseStats.{STR,INT,WIS,SPD,CON}
--   MSDP.Room     Gravity vnum name area, and from GMCP Room.Info every field it sends,
--                 Room.chars (Room.Chars) and Room.items (Room.Items)
--   MSDP.Target   name level Health MaxHealth
--   MSDP.Inventory  GMCP Char.Inv: { [key] = { key, name, count, ... } }  (nil until the first list)
--   MSDP.Equip      GMCP Char.Equip: the worn items
--                 npcs pcs total (how many are in the room)
--   MSDP.cmd_stack, MSDP.server_id, MSDP.update_time, MSDP.world_time, MSDP.server_time,
--   MSDP.boss_respawn_at (epoch seconds), Player.HighTension, Player.Sparking (true/false)
--   MSDP.raw[<VARIABLE>] (anything not listed above, as the server sent it)
-- and these events:
--   MSDP.changed (kind, field, value)   kind = Player | Stats | BaseStats | Room | Target | MSDP |
--                                       Inventory | Equip | raw
--   MSDP.tick                           the server's update tick (UPDATE_EPOCH)
--   MSDP.loaded                         this package (re)loaded; copy everything again
-- and these functions:
--   MSDP:report()        (re)subscribe to every variable
--   MSDP:last_update()   seconds since the last server tick
--   MSDP.carrying(text)  how many items whose name contains `text` you carry (GMCP), or nil
--   MSDP.mastered(buff)  whether BUFF_MASTERY lists that buff
--
-- The MUD no longer sends CHARACTER_NAME, RACE or BASE_PL, so those come from your
-- `score` sheet instead; if the server ever sends them again, its values win.
MSDP = MSDP or {}
local unpack = unpack or table.unpack
local M = MSDP

M.Player    = M.Player or {}
M.Player.Stats     = M.Player.Stats or {}
M.Player.BaseStats = M.Player.BaseStats or {}
M.Room      = M.Room or {}
M.Target    = M.Target or {}
M.raw       = M.raw or {}
M.debug     = M.debug or false

-- The variables we know how to convert: VARIABLE = { table, field, kind of value }
local NUM, STR, BOOL = "number", "string", "boolean"
M.MAP = {
  POWERLEVEL = { "Player", "Pl", NUM },           POWERLEVEL_MAX = { "Player", "MaxPl", NUM },
  BASE_PL = { "Player", "BasePl", NUM },          LEVEL = { "Player", "Level", NUM },
  KI = { "Player", "Ki", NUM },                   KI_MAX = { "Player", "MaxKi", NUM },
  GODKI = { "Player", "GK", NUM },                GODKI_MAX = { "Player", "MaxGK", NUM },
  FATIGUE = { "Player", "Fatigue", NUM },         FATIGUE_MAX = { "Player", "MaxFatigue", NUM },
  ZENNI = { "Player", "Zenni", NUM },             TOKENS = { "Player", "Tokens", NUM },
  EPOINTS = { "Player", "EPoints", NUM },         HITROLL = { "Player", "Hitroll", NUM },
  DAMROLL = { "Player", "Damroll", NUM },         ARMOR = { "Player", "Armor", NUM },
  MAX_GRAVITY = { "Player", "MaxGravity", NUM },  UBS = { "Player", "UBS", NUM },
  LBS = { "Player", "LBS", NUM },                 DARK_ENERGY = { "Player", "DarkEnergy", NUM },
  MAX_DENERGY = { "Player", "MaxDarkEnergy", NUM },
  HUNGER = { "Player", "Hunger", NUM },           THIRST = { "Player", "Thirst", NUM },
  RAGE = { "Player", "Rage", NUM },
  COMBO_HISTORY = { "Player", "ComboHistory", STR },
  AFFECTS = { "Player", "Affects", STR },
  CHARACTER_NAME = { "Player", "name", STR },     RACE = { "Player", "race", STR },
  ROOM_GRAVITY = { "Room", "Gravity", NUM },      ROOM_VNUM = { "Room", "vnum", NUM },
  OPPONENT_NAME = { "Target", "name", STR },      OPPONENT_LEVEL = { "Target", "level", NUM },
  OPPONENT_HEALTH = { "Target", "Health", NUM },  OPPONENT_HEALTH_MAX = { "Target", "MaxHealth", NUM },
  CMD_STACK = { "MSDP", "cmd_stack", NUM },
  AREA_NAME = { "Room", "area", STR },            ROOM_NAME = { "Room", "name", STR },
  LUCKY_TAILS = { "Player", "Tails", NUM },       BUFF_MASTERY = { "Player", "BuffMastery", STR },
  HAS_ALL_DRAGONBALLS = { "Player", "HasAllDragonballs", BOOL },
  LEARNED_SKILLS = { "Player", "LearnedSkills", STR },
  SERVER_ID = { "MSDP", "server_id", STR },       UPDATE_TIME = { "MSDP", "update_time", STR },
  WORLD_TIME = { "MSDP", "world_time", STR },
  -- not in the client's list, but the server reports them
  NPC_IN_ROOM = { "Room", "npcs", NUM },          PC_IN_ROOM = { "Room", "pcs", NUM },
  TOTAL_IN_ROOM = { "Room", "total", NUM },       BOSS_RESPAWN_AT = { "MSDP", "boss_respawn_at", NUM },
  HIGH_TENSION = { "Player", "HighTension", BOOL }, SPARKING = { "Player", "Sparking", BOOL },
  SERVER_TIME = { "MSDP", "server_time", NUM },
}
for _, stat in ipairs({ "STR", "INT", "WIS", "SPD", "CON" }) do
  M.MAP[stat] = { "Stats", stat, NUM }
  M.MAP[stat .. "_BASE"] = { "BaseStats", stat, NUM }
end

-- An older copy kept these in MSDP.raw before it knew them: don't show them twice
for name in pairs(M.MAP) do M.raw[name] = nil end

-- Asked for on every connect, in case the server can't list its variables
M.KNOWN = { "UPDATE_EPOCH" }
for name in pairs(M.MAP) do M.KNOWN[#M.KNOWN + 1] = name end
table.sort(M.KNOWN)

local function tableFor(kind)
  if kind == "Player" or kind == "Room" or kind == "Target" then return M[kind] end
  if kind == "Inventory" or kind == "Equip" then return {} end   -- set by the GMCP handlers
  if kind == "Stats" or kind == "BaseStats" then return M.Player[kind] end
  if kind == "MSDP" then return M end
  return M.raw
end

-- Store one value and tell everyone. `source` "score" never overwrites a value the server sent.
function M.set(kind, field, value, source)
  if value == nil then return end
  if source == "score" and M._fromServer and M._fromServer[kind .. "." .. field] then return end
  if source ~= "score" then
    M._fromServer = M._fromServer or {}
    M._fromServer[kind .. "." .. field] = true
  end
  tableFor(kind)[field] = value
  raiseEvent("MSDP.changed", kind, field, value)
end

local function convert(name)
  local value = msdp and msdp[name]
  local map = M.MAP[name]
  if not map then
    M.set("raw", name, value)
    return
  end
  if map[3] == NUM then
    value = tonumber((tostring(value or ""):gsub(",", "")))
  elseif map[3] == BOOL then
    local v = tostring(value or ""):lower()
    if v == "" then return end
    value = v == "1" or v == "true" or v == "yes"
  elseif value == "" and map[1] == "Player" and (map[2] == "name" or map[2] == "race") then
    return                                    -- an empty character name/race isn't information
                                              -- (an empty OPPONENT_NAME is: it means no target)
  end
  M.set(map[1], map[2], value)
end

function M.onVariable(event)
  local name = event:sub(6)                   -- "msdp.KI" -> "KI"
  if name == "UPDATE_EPOCH" then
    if not M.ticked and M.debug then cecho("\n<yellow>[MSDP] Receiving updates\n") end
    M.ticked = true
    raiseEvent("MSDP.tick")
    return
  end
  if name == "REPORTABLE_VARIABLES" then return M.onList() end
  convert(name)
end

-- Listen for a variable (once per name, however often we subscribe)
M._listening = M._listening or {}
local function listen(name)
  if M._listening[name] then return end
  M._listening[name] = true
  registerNamedEventHandler("MSDP", name, "msdp." .. name, M.onVariable)
end

function M.subscribe(names)
  for _, name in ipairs(names) do listen(name) end
  if #names > 0 then sendMSDP("REPORT", unpack(names)) end
end

-- The server's own list of what it can report: subscribe to all of it, plus the
-- known variables (so UPDATE_EPOCH and friends are never lost if the list skips them)
function M.onList()
  local list = msdp and msdp.REPORTABLE_VARIABLES
  if type(list) ~= "table" then return end
  local seen, names = {}, {}
  local function add(name)
    if type(name) == "string" and not seen[name] then seen[name] = true; names[#names + 1] = name end
  end
  for k, v in pairs(list) do add(type(k) == "number" and v or k) end
  M.serverCount = #names
  for _, name in ipairs(M.KNOWN) do add(name) end
  table.sort(names)
  M.reportable = names
  M.subscribe(names)
end

function M:report()
  M.ticked = false
  listen("REPORTABLE_VARIABLES")
  sendMSDP("LIST", "REPORTABLE_VARIABLES")
  M.subscribe(M.reportable or M.KNOWN)
end

function M:last_update()
  return getEpoch() - tonumber((msdp and msdp.UPDATE_EPOCH) or 0)
end

-- ---------------------------------------------------------------- score sheet
-- Called by the package's score triggers
function M.fromScore(field, text)
  text = (text or ""):match("^%s*(.-)%s*$")
  if text == "" then return end
  if field == "BasePl" then
    M.set("Player", "BasePl", tonumber((text:gsub(",", ""))), "score")
  else
    M.set("Player", field, text, "score")
  end
end

-- ---------------------------------------------------------------- GMCP
-- CKMud also sends GMCP, the packages the CKMud client asks for. Mudlet keeps it in its `gmcp`
-- table; this copies the useful parts next to the MSDP values.
M.GMCP = { "Room 1", "Room.Casino 1", "Room.Chars 1", "Room.Combat 1", "Room.Items 1",
           "Char.Equip 1", "Char.Inv 1", "Trade 1", "Help 1" }
M.gmcpSeen = M.gmcpSeen or {}                 -- module -> { count, at }

function M.gmcpSupports()
  if type(sendGMCP) ~= "function" then return end
  local q = {}
  for i, v in ipairs(M.GMCP) do q[i] = '"' .. v .. '"' end
  sendGMCP("Core.Supports.Add [" .. table.concat(q, ", ") .. "]")
end

local function gmcpValue(path)
  local t = gmcp
  for part in path:gmatch("[^%.]+") do
    if type(t) ~= "table" then return nil end
    t = t[part]
  end
  return t
end

function M.onRoomInfo(data)
  if type(data) ~= "table" then return end
  M.Room.info = data
  for k, v in pairs(data) do
    if type(k) == "string" and type(v) ~= "table" then
      if k == "vnum" then v = tonumber(v) or v end
      if M.Room[k] ~= v then M.set("Room", k, v) end
    end
  end
end

-- Char.Inv.List is the whole inventory; Char.Inv.Delta adds, updates and removes stacks by key.
-- A delta that doesn't fit what we have means we missed something: drop it until the next list.
function M.onInventory(kind, data)
  if type(data) ~= "table" then return end
  if kind == "List" then
    local inv = {}
    for _, s in ipairs(data.stacks or {}) do
      if type(s) == "table" and s.key ~= nil then inv[s.key] = s end
    end
    M.Inventory = inv
  elseif M.Inventory then
    local inv = M.Inventory
    for _, list in ipairs({ data.add or {}, data.update or {} }) do
      for _, s in ipairs(list) do if type(s) == "table" and s.key ~= nil then inv[s.key] = s end end
    end
    for _, key in ipairs(data.remove or {}) do inv[key] = nil end
  else
    return
  end
  M.set("Inventory", "stacks", M.Inventory)
end

function M.carrying(text)
  if not M.Inventory then return nil end
  text = tostring(text):lower()
  local n = 0
  for _, s in pairs(M.Inventory) do
    if tostring(s.name or ""):lower():find(text, 1, true) then n = n + (tonumber(s.count) or 1) end
  end
  return n
end

function M.mastered(buff)
  buff = tostring(buff):lower()
  for name in tostring(M.Player.BuffMastery or ""):lower():gmatch("[^,]+") do
    if name:match("^%s*(.-)%s*$") == buff then return true end
  end
  return false
end

local GMCP_HANDLERS = {
  ["Room.Info"] = M.onRoomInfo,
  ["Room.Chars"] = function(d) if type(d) == "table" then M.set("Room", "chars", d.chars or d) end end,
  ["Room.Items"] = function(d) if type(d) == "table" then M.set("Room", "items", d.items or d) end end,
  ["Char.Inv.List"] = function(d) M.onInventory("List", d) end,
  ["Char.Inv.Delta"] = function(d) M.onInventory("Delta", d) end,
  ["Char.Equip"] = function(d) if type(d) == "table" then M.Equip = d.items or d; M.set("Equip", "items", M.Equip) end end,
}
-- The rest is only counted (msdp gmcp); read it from Mudlet's gmcp table
for _, name in ipairs({ "Room.Map", "Room.Combat", "Room.Casino", "Trade", "Help" }) do GMCP_HANDLERS[name] = GMCP_HANDLERS[name] or false end

function M.onGMCP(event)
  local name = event:sub(6)                   -- "gmcp.Room.Info" -> "Room.Info"
  local seen = M.gmcpSeen[name] or { count = 0 }
  seen.count, seen.at = seen.count + 1, getEpoch()
  M.gmcpSeen[name] = seen
  local fn = GMCP_HANDLERS[name]
  if fn then fn(gmcpValue(name)) end
end
for name in pairs(GMCP_HANDLERS) do
  registerNamedEventHandler("MSDP", "gmcp." .. name, "gmcp." .. name, M.onGMCP)
end

-- ---------------------------------------------------------------- Mudlet's protocol settings
-- MSDP and GMCP have to be ticked in Mudlet's settings (per profile) or the server never sends
-- them. This turns them on when they're off, says so, and reconnects once (a protocol is only
-- agreed when the connection starts). It never turns anything off. `msdp protocols off` stops it.
M.PROTOCOLS = { { "enableMSDP", "MSDP", "your stats" }, { "enableGMCP", "GMCP", "room, inventory and equipment" } }
M.RECONNECT_GAP = 60                 -- at most one automatic reconnect a minute
local SETTINGS = (type(getMudletHomeDir) == "function" and getMudletHomeDir() or ".") .. "/msdp_settings.lua"
if M.autoProtocols == nil then
  M.autoProtocols = true
  local t = {}
  if type(table.load) == "function" and pcall(table.load, SETTINGS, t) and t.autoProtocols == false then
    M.autoProtocols = false
  end
end
local function saveSettings()
  if type(table.save) == "function" then pcall(table.save, SETTINGS, { autoProtocols = M.autoProtocols }) end
end
local function say(color, text) cecho("\n<" .. color .. ">[MSDP] <white>" .. text .. "\n") end

-- The old CK Score package forced GMCP off on every connect ("Reconnecting to fix Mudlet Protocol
-- Settings": GMCP, MSP and MSSP off, MNES on, then a reconnect). Its handlers can outlive an
-- upgrade in Mudlet's memory, and it would undo our change, so drop them by name. True if found.
function M.dropOldScore()
  local found = false
  if type(getNamedEventHandlers) == "function" then
    local ok, names = pcall(getNamedEventHandlers, "Score")
    for _, n in ipairs(ok and type(names) == "table" and names or {}) do
      if n == "Enforce Protocols" or n == "Enforce Protocols on Install" then found = true end
    end
  end
  if type(deleteNamedEventHandler) == "function" then
    pcall(deleteNamedEventHandler, "Score", "Enforce Protocols")
    pcall(deleteNamedEventHandler, "Score", "Enforce Protocols on Install")
  end
  return found
end
M.dropOldScore()

-- Each protocol's setting: true/false, or nil when this Mudlet can't tell
function M.protocolState()
  local out = {}
  for _, p in ipairs(M.PROTOCOLS) do
    local ok, v = false, nil
    if type(getConfig) == "function" then ok, v = pcall(getConfig, p[1]) end
    if ok and type(v) == "boolean" then out[p[1]] = v end
  end
  return out
end

-- Turn on what's off and say what was done. why: "connect" | "load" | "command"
function M.checkProtocols(why)
  if why ~= "command" and not M.autoProtocols then return false end
  if M.dropOldScore() then
    say("yellow", "Found the old CK Score package's check that turns GMCP off on every connect " ..
      "(\"Reconnecting to fix Mudlet Protocol Settings\"). Removed it from this session; uninstall the old Score " ..
      "package (Package Manager) so it doesn't come back next time Mudlet starts.")
  end
  if type(getConfig) ~= "function" or type(setConfig) ~= "function" then return false end
  local state, changed = M.protocolState(), {}
  for _, p in ipairs(M.PROTOCOLS) do
    if state[p[1]] == false then
      local ok = pcall(setConfig, p[1], true)
      local now = select(2, pcall(getConfig, p[1]))
      if ok and now == true then
        changed[#changed + 1] = p[2]
        say("yellow", p[2] .. " was off in Mudlet's settings for this profile, so the server wasn't sending " .. p[3] ..
          ". Turned it on: setConfig(\"" .. p[1] .. "\", true) (Settings, Special options).")
      else
        say("red", p[2] .. " is off in Mudlet's settings and couldn't be turned on. Tick it in Settings, Special options.")
      end
    end
  end
  if #changed == 0 then return false end
  local connected = true
  if type(getConnectionInfo) == "function" then
    local ok, _, _, isConnected = pcall(getConnectionInfo)
    if ok and isConnected ~= nil then connected = isConnected end
  end
  local now = type(getEpoch) == "function" and getEpoch() or os.time()
  if not connected then
    say("white", "It applies from your next connection.")
  elseif M.lastAutoReconnect and now - M.lastAutoReconnect < M.RECONNECT_GAP then
    say("white", "Not reconnecting again so soon (once a minute at most): reconnect yourself for " ..
      table.concat(changed, " and ") .. " to start.")
  elseif type(reconnect) == "function" then
    M.lastAutoReconnect = now
    say("yellow", "A protocol is only agreed when the connection starts, so reconnecting once now for " ..
      table.concat(changed, " and ") .. ". (msdp protocols off stops MSDP changing these settings.)")
    reconnect()
  end
  return true
end

registerNamedEventHandler("MSDP", "connect", "sysConnectionEvent", function()
  if M.checkProtocols("connect") then return end   -- reconnecting: subscribe on the new connection
  M.Inventory, M.gmcpSeen = nil, {}
  M:report()
  M.gmcpSupports()
end)

-- "Copyover recovery complete.": the server restarted and forgot our subscriptions
function M.onCopyover()
  M:report()
  M.gmcpSupports()
end

-- MSDP only reports a variable when it changes, so after a reload replay what is
-- already in Mudlet's msdp table, then let the other packages copy it all.
function M.seed()
  if type(msdp) == "table" then
    for name in pairs(msdp) do
      if name == "UPDATE_EPOCH" then M.ticked = true
      elseif name ~= "REPORTABLE_VARIABLES" and type(msdp[name]) ~= "table" then convert(name) end
    end
  end
  -- GMCP snapshots too (the inventory isn't one: its deltas pile up, and MSDP.Inventory
  -- survives a reload anyway)
  if type(gmcp) == "table" then
    for _, name in ipairs({ "Room.Info", "Room.Chars", "Room.Items", "Char.Equip" }) do
      local v = gmcpValue(name)
      if v ~= nil then GMCP_HANDLERS[name](v) end
    end
  end
  raiseEvent("MSDP.loaded")
end

for _, name in ipairs(M.KNOWN) do listen(name) end
listen("REPORTABLE_VARIABLES")
M.seed()

-- ---------------------------------------------------------------- `msdp` alias
local function show(label, t, keys)
  local parts = {}
  for _, k in ipairs(keys) do
    if t[k] ~= nil then parts[#parts + 1] = k .. "=" .. tostring(t[k]) end
  end
  cecho("  <yellow>" .. label .. "<white> " .. (#parts > 0 and table.concat(parts, "  ") or "-") .. "\n")
end

function M.command(cmd, arg)
  if cmd == nil or cmd == "help" then
    cecho("\n<cyan>MSDP commands:\n")
    cecho("  <yellow>msdp status   <white>What the server is sending, and when it last did\n")
    cecho("  <yellow>msdp show     <white>All current values\n")
    cecho("  <yellow>msdp report   <white>Subscribe to every variable again (and GMCP)\n")
    cecho("  <yellow>msdp gmcp     <white>Which GMCP messages the server has sent\n")
    cecho("  <yellow>msdp protocols     <white>Whether MSDP and GMCP are on in Mudlet's settings\n")
    cecho("  <yellow>msdp protocols on|off  <white>Turn them on by itself (and reconnect once) when they're off; default on\n")
    cecho("  <yellow>msdp debug on|off  <white>Say when updates start arriving\n")
    cecho("  <yellow>msdp update   <white>Update MSDP to the latest release\n")
  elseif cmd == "status" then
    local count = 0
    for _ in pairs(M._fromServer or {}) do count = count + 1 end
    cecho("\n<cyan>MSDP status:\n")
    cecho(string.format("  <white>Last update: %s   Variables from the server: %d   Reportable: %s\n",
      M.ticked and (M:last_update() .. "s ago") or "<red>none yet<white>", count,
      M.serverCount or "not listed yet"))
    cecho("  <white>Name: " .. tostring(M.Player.name or "-") .. "   Race: " .. tostring(M.Player.race or "-") ..
          "   Base PL: " .. tostring(M.Player.BasePl or "-") .. "  <grey>(type score to fill these in)\n")
  elseif cmd == "show" then
    cecho("\n<cyan>MSDP values:\n")
    local p = {}
    for k, v in pairs(M.Player) do if type(v) ~= "table" then p[#p + 1] = k end end
    table.sort(p)
    show("Player", M.Player, p)
    show("Stats", M.Player.Stats, { "STR", "INT", "WIS", "SPD", "CON" })
    show("BaseStats", M.Player.BaseStats, { "STR", "INT", "WIS", "SPD", "CON" })
    local room = {}
    for k, v in pairs(M.Room) do if type(v) ~= "table" then room[#room + 1] = k end end
    table.sort(room)
    show("Room", M.Room, room)
    if M.Room.chars then cecho("  <yellow>Here<white> " .. #M.Room.chars .. " characters, " .. #(M.Room.items or {}) .. " items\n") end
    if M.Inventory then
      local n = 0
      for _ in pairs(M.Inventory) do n = n + 1 end
      cecho("  <yellow>Inventory<white> " .. n .. " stacks   <yellow>Equipped<white> " .. #(M.Equip or {}) .. " items\n")
    end
    show("Target", M.Target, { "name", "level", "Health", "MaxHealth" })
    local server = { server_id = M.server_id, world_time = M.world_time, update_time = M.update_time,
                     server_time = M.server_time, cmd_stack = M.cmd_stack }
    if M.boss_respawn_at then
      local now = (M.server_time or 0) > 0 and M.server_time or os.time()
      local left = M.boss_respawn_at - now
      server.boss_respawn_at = M.boss_respawn_at .. (left >= 0
        and string.format(" (in %dm%02ds)", math.floor(left / 60), math.floor(left % 60)) or " (passed)")
    end
    show("Server", server, { "server_id", "world_time", "update_time", "server_time", "cmd_stack", "boss_respawn_at" })
    local r = {}
    for k in pairs(M.raw) do r[#r + 1] = k end
    table.sort(r)
    show("Other", M.raw, r)
  elseif cmd == "gmcp" then
    cecho("\n<cyan>GMCP from the server:\n")
    local names = {}
    for name in pairs(M.gmcpSeen) do names[#names + 1] = name end
    table.sort(names)
    if #names == 0 then cecho("  <white>Nothing yet. Type msdp report, then move a room.\n") end
    for _, name in ipairs(names) do
      local s = M.gmcpSeen[name]
      cecho(string.format("  <yellow>%-14s<white> %d times, last %ds ago\n", name, s.count, getEpoch() - s.at))
    end
  elseif cmd == "report" then
    M:report()
    M.gmcpSupports()
    cecho("\n<white>[MSDP] Subscribed again\n")
  elseif cmd == "protocols" and (arg == "on" or arg == "off") then
    M.autoProtocols = arg == "on"
    saveSettings()
    say("white", arg == "on" and "MSDP and GMCP are turned on by themselves when they're off (and the game reconnected once)."
      or "Leaving Mudlet's MSDP and GMCP settings alone.")
    if arg == "on" then M.checkProtocols("command") end
  elseif cmd == "protocols" then
    local state = M.protocolState()
    cecho("\n<cyan>Mudlet protocol settings for this profile:\n")
    for _, p in ipairs(M.PROTOCOLS) do
      local v = state[p[1]]
      cecho(string.format("  <yellow>%-5s<white> %s\n", p[2], v == true and "<green>on" or v == false and "<red>off" or "<grey>unknown"))
    end
    cecho("  <white>Turned on by MSDP when off: " .. (M.autoProtocols and "<green>yes" or "<red>no") .. "<white>  (msdp protocols on|off)\n")
  elseif cmd == "debug" and (arg == "on" or arg == "off") then
    M.debug = arg == "on"
    cecho("\n<white>[MSDP] Debug " .. arg .. "\n")
  else
    cecho("\n<yellow>[MSDP] Unknown command. Type msdp\n")
  end
end

-- just installed or reloaded: check the settings now (connected: reconnect once if one was off)
if type(tempTimer) == "function" then tempTimer(1, function() M.checkProtocols("load") end) end
