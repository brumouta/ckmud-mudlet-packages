-- CKMud client compatibility, the first script of every plugin built by tools/build_plugins.py.
-- The client's sandbox (Plugin API) has no os library, only io.exists, no tempTrigger, no line
-- editing (deleteLine), no sendAll and no Geyser. This fills in what our packages use, so their
-- Mudlet code runs as it is. In Mudlet (mud.plugin missing) it does nothing.
if type(mud) == 'table' and type(mud.plugin) == 'table' then
  local function now() return getEpoch() end

  -- os.time / os.clock from getEpoch. The sandbox has no time zone, so os.date is UTC.
  os = os or {}
  os.time = os.time or function(t)
    if type(t) ~= 'table' then return math.floor(now()) end
    -- days from civil (UTC), for os.time{year=..., month=..., day=...}
    local y, m, d = t.year, t.month or 1, t.day or 1
    y = y - (m <= 2 and 1 or 0)
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local doy = math.floor((153 * (m + (m > 2 and -3 or 9)) + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    local days = era * 146097 + doe - 719468
    return days * 86400 + (t.hour or 12) * 3600 + (t.min or 0) * 60 + (t.sec or 0)
  end
  os.clock = os.clock or now
  os.date = os.date or function(fmt, t)
    fmt = fmt or '%c'
    local s = math.floor(t or now())
    local days, rem = math.floor(s / 86400), s % 86400
    -- civil from days (UTC)
    local z = days + 719468
    local era = math.floor(z / 146097)
    local doe = z - era * 146097
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
    local mp = math.floor((5 * doy + 2) / 153)
    local d = doy - math.floor((153 * mp + 2) / 5) + 1
    local m = mp + (mp < 10 and 3 or -9)
    local y = yoe + era * 400 + (m <= 2 and 1 or 0)
    local H, M, S = math.floor(rem / 3600), math.floor(rem % 3600 / 60), rem % 60
    if fmt:find('^!?%*t') then
      return { year = y, month = m, day = d, hour = H, min = M, sec = S, wday = (days + 4) % 7 + 1, yday = doy, isdst = false }
    end
    local parts = { Y = y, m = ('%02d'):format(m), d = ('%02d'):format(d), H = ('%02d'):format(H),
                    M = ('%02d'):format(M), S = ('%02d'):format(S), y = ('%02d'):format(y % 100), Z = 'UTC', ['%'] = '%' }
    parts.c = ('%d-%s-%s %s:%s:%s UTC'):format(y, parts.m, parts.d, parts.H, parts.M, parts.S)
    parts.x, parts.X = ('%d-%s-%s'):format(y, parts.m, parts.d), ('%s:%s:%s'):format(parts.H, parts.M, parts.S)
    return (fmt:gsub('^!', ''):gsub('%%(.)', function(c) return tostring(parts[c] or ('%' .. c)) end))
  end

  -- Saved files exist only as io.exists. Our packages use io.open to ask whether a file is there.
  if io and not io.open and io.exists then
    io.open = function(path)
      if io.exists(path) then
        return { close = function() return true end, read = function() return nil end,
                 lines = function() return function() return nil end end, write = function() return nil end }
      end
      return nil, tostring(path) .. ': No such file or directory'
    end
  end

  -- tempTrigger(substring): a regex trigger with the text escaped
  if not tempTrigger then
    tempTrigger = function(text, fn, expire)
      local rx = tostring(text):gsub('[%.%*%+%?%^%$%{%}%(%)%|%[%]\\/]', '\\%0')
      return tempRegexTrigger(rx, fn, expire)
    end
  end

  -- The client can't edit the output: a gag shows the line anyway. No taskbar flash either.
  deleteLine = deleteLine or function() end
  alert = alert or function() end

  -- Named timers (Mudlet 4.14+): one per (user, name), replaced when registered again
  local named = {}
  local function key(user, name) return tostring(user) .. '\0' .. tostring(name) end
  deleteNamedTimer = deleteNamedTimer or function(user, name)
    local t = named[key(user, name)]
    if not t then return false end
    if t.id then killTimer(t.id) end
    named[key(user, name)] = nil
    return true
  end
  stopNamedTimer = stopNamedTimer or function(user, name)
    local t = named[key(user, name)]
    if not t or not t.id then return false end
    killTimer(t.id); t.id = nil
    return true
  end
  local function arm(k, t)
    t.id = tempTimer(t.secs, function()
      if named[k] ~= t then return end
      if not t.repeating then named[k] = nil else arm(k, t) end
      t.fn()
    end)
  end
  resumeNamedTimer = resumeNamedTimer or function(user, name)
    local k = key(user, name)
    local t = named[k]
    if not t or t.id then return false end
    arm(k, t)
    return true
  end
  registerNamedTimer = registerNamedTimer or function(user, name, secs, fn, repeating)
    deleteNamedTimer(user, name)
    local k = key(user, name)
    local t = { secs = secs, fn = fn, repeating = repeating and true or false }
    named[k] = t
    arm(k, t)
    return true
  end

  sendAll = sendAll or function(...)
    local args, echo = { ... }, true
    if type(args[#args]) == 'boolean' then echo = table.remove(args) end
    for _, c in ipairs(args) do send(c, echo) end
  end

  -- cechoLink([window,] text, command, hint): the text, without the link
  cechoLink = cechoLink or function(a, b, c, d)
    if type(c) == 'string' and type(d) ~= 'function' and type(b) == 'string' and b:find('[<>]') then return cecho(b) end
    return cecho(a)
  end

  display = display or function(v)
    local function dump(x, depth)
      if type(x) ~= 'table' then return tostring(x) end
      if depth > 3 then return '{...}' end
      local out = {}
      for k, val in pairs(x) do out[#out + 1] = tostring(k) .. ' = ' .. dump(val, depth + 1) end
      return '{ ' .. table.concat(out, ', ') .. ' }'
    end
    echo(dump(v, 0) .. '\n')
  end

  -- The client's cecho knows green, red, white, yellow, slate_grey, sky_blue, ansiLightBlack and
  -- reset, and prints any other <tag> as text. Map the other colours our packages use; leave the
  -- rest (help placeholders such as <name>) to show as they are.
  local KNOWN = { green = 1, red = 1, white = 1, yellow = 1, slate_grey = 1, sky_blue = 1, ansiLightBlack = 1, reset = 1 }
  local COLOURS = { cyan = 'sky_blue', grey = 'slate_grey', gray = 'slate_grey', dim_gray = 'ansiLightBlack',
                    dim_grey = 'ansiLightBlack', medium_purple = 'sky_blue', magenta = 'sky_blue', orange = 'yellow',
                    light_blue = 'sky_blue', dark_grey = 'ansiLightBlack', gold = 'yellow' }
  local rawCecho = cecho
  cecho = function(a, b)
    local text = b ~= nil and b or a      -- cecho(window, text): there is only the main window
    return rawCecho((tostring(text):gsub('<([%a_]+):?([%a_]*)>', function(fg, bg)
      local c = KNOWN[fg] and fg or COLOURS[fg]
      if c then return '<' .. c .. '>' end
    end)))
  end

  -- `<prefix> update` in Mudlet downloads the newest package; the client updates plugins itself
  CKMudUpdate = function() cecho('<yellow>The client updates its plugins itself: see Plugins.\n') end
end
