-- CKMud client plugin card, the last script of every plugin built by tools/build_plugins.py.
-- build_plugins.py puts `local PLUGIN = {...}` (from the package's package.json "plugin" block)
-- in front of this. In Mudlet (mud.plugin missing) it does nothing.
--
-- Registers the plugin (Plugins dashboard card: Help, Stop, status line, help) and, for packages
-- that walk or fight, takes plugin control before the first command: every send waits until the
-- client grants movement/combat, and control goes back after a quiet spell or a stop. If another
-- plugin or the client takes it, the package is stopped.
if type(mud) == 'table' and type(mud.plugin) == 'table' then
  local ID = PLUGIN.id
  local actions = { { key = 'help', label = 'Help' } }
  if PLUGIN.stop then actions[#actions + 1] = { key = 'stop', label = 'Stop' } end
  for _, a in ipairs(PLUGIN.actions or {}) do actions[#actions + 1] = { key = 'cmd' .. #actions, label = a[1], command = a[2] } end
  local commands = {}
  for _, c in ipairs(PLUGIN.commands) do commands[#commands + 1] = { command = c[1], description = c[2] } end
  local regActions = {}
  for _, a in ipairs(actions) do regActions[#regActions + 1] = { key = a.key, label = a.label } end

  local P = mud.plugin.register {
    api = 1, id = ID, name = PLUGIN.name, version = PLUGIN.version,
    description = PLUGIN.description,
    actions = regActions,
    help = { summary = PLUGIN.summary, commands = commands },
  }

  local IDLE = 30            -- seconds without a command before control goes back
  local ctl = { owned = false, asking = false, queue = {}, idle = nil, ask = nil }
  local function status(state, detail) P.status { state = state, detail = detail } end
  local function quiet() status('Stopped', 'Type ' .. PLUGIN.help .. ' for the commands') end

  local function release()
    if ctl.idle then killTimer(ctl.idle); ctl.idle = nil end
    if ctl.ask then killTimer(ctl.ask); ctl.ask = nil end
    ctl.queue, ctl.asking = {}, false
    if ctl.owned then ctl.owned = false; P.release() end
    quiet()
  end
  local function stopPackage()
    if not PLUGIN.stop or ctl.stopping then return end
    ctl.stopping = true                  -- what the package sends while stopping is dropped
    pcall(expandAlias, PLUGIN.stop, false)
    ctl.stopping = false
  end

  registerAnonymousEventHandler('ck.plugin.' .. ID .. '.action', function(_, key)
    if key == 'help' then return expandAlias(PLUGIN.help, false) end
    if key == 'stop' then stopPackage(); return release() end
    for _, a in ipairs(actions) do if a.key == key and a.command then return expandAlias(a.command, false) end end
  end)

  if #PLUGIN.control > 0 then
    local raw = send
    -- Commands that only look (no walking, no fighting) go out without control
    local FREE = { '^look$', '^l$', '^score', '^uptime$', '^inv', '^eq', '^equipment$', '^aff', '^time$',
                   '^who', '^worth$', '^help', '^survey$', '^radar', '^scan$', '^sense', '^weather$' }
    for _, f in ipairs(PLUGIN.free or {}) do FREE[#FREE + 1] = f end
    local function free(cmd)
      cmd = tostring(cmd):lower()
      for _, f in ipairs(FREE) do if cmd:find(f) then return true end end
    end
    local function touch()
      if ctl.idle then killTimer(ctl.idle) end
      ctl.idle = tempTimer(IDLE, function() ctl.idle = nil; release() end)
    end
    send = function(cmd, echo)
      if ctl.stopping then return end
      if ctl.owned then raw(cmd, echo); return touch() end
      if free(cmd) then return raw(cmd, echo) end
      ctl.queue[#ctl.queue + 1] = { cmd, echo }
      if ctl.asking then return end
      ctl.asking = true
      status('Waiting', 'Waiting for ' .. table.concat(PLUGIN.control, ' and ') .. ' control')
      ctl.ask = tempTimer(10, function()
        ctl.ask = nil
        if ctl.owned then return end
        P.log('No answer to the control request; stopped.', 'warning')
        stopPackage(); release()
      end)
      P.claim(PLUGIN.control)
    end
    registerAnonymousEventHandler('ck.plugin.' .. ID .. '.control', function(_, result, by)
      if result == 'granted' then
        if ctl.ask then killTimer(ctl.ask); ctl.ask = nil end
        ctl.owned, ctl.asking = true, false
        status('Running', 'Has ' .. table.concat(PLUGIN.control, ' and ') .. ' control')
        local q = ctl.queue
        ctl.queue = {}
        for _, c in ipairs(q) do raw(c[1], c[2]) end
        touch()
      elseif result == 'denied' or result == 'revoked' then
        ctl.owned = false
        P.log((result == 'denied' and 'Control is busy' or 'Control was taken') .. (by and (': ' .. tostring(by)) or '') .. '. Stopped.', 'warning')
        cecho('<yellow>' .. PLUGIN.name .. ': ' .. (by and (tostring(by) .. ' has') or 'another plugin has') .. ' control, so it stopped. Try again when it is free.\n')
        stopPackage(); release()
      end
    end)
    registerAnonymousEventHandler('sysDisconnectionEvent', function() stopPackage(); release() end)
  end

  quiet()
end
