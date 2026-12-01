-- CKMudUpdate("<Package>"[, "<asset>"[, currentVersion]]): the `<prefix> update` command of every package in
-- brumouta/ckmud-mudlet-packages. Downloads the package's .mpackage (or the release asset named,
-- e.g. "gumshoe.xml") from the latest release first and only then swaps it in, so a failed
-- download (offline, or the repo not public yet) leaves the installed copy alone. tools/build.py
-- adds this file to every package. It says which version you had and which one you got
-- (currentVersion, a function, reads the running copy's version when Package Manager has none).
CKMudUpdate_RELEASES = "https://github.com/brumouta/ckmud-mudlet-packages/releases/latest/download/"
-- Names older copies were installed under: uninstalled too, so the update doesn't leave two copies
CKMudUpdate_LEGACY = { DataLords2 = { "dl2" }, Gumshoe = { "gumshoe" } }

local function say(color, msg) cecho("\n<" .. color .. ">[update] <white>" .. msg .. "\n") end

-- the version inside a downloaded .xml package (an .mpackage is zipped: unknown, so it installs)
local function downloadedVersion(file)
  if not file:match("%.xml$") or not io or not io.open then return nil end
  local ok, f = pcall(io.open, file, "r")
  if not ok or not f or not f.read then return nil end
  local text = f:read("*a") or ""
  f:close()
  return text:match("VERSION = '(%d[%d%.]*)'") or text:match('VERSION = "(%d[%d%.]*)"')
end

-- true when version a is older than b ("1.14.5" < "1.15.1")
local function older(a, b)
  local x, y = {}, {}
  for n in tostring(a):gmatch("%d+") do x[#x + 1] = tonumber(n) end
  for n in tostring(b):gmatch("%d+") do y[#y + 1] = tonumber(n) end
  if #x == 0 or #y == 0 then return false end
  for i = 1, math.max(#x, #y) do
    if (x[i] or 0) ~= (y[i] or 0) then return (x[i] or 0) < (y[i] or 0) end
  end
  return false
end

local function versionOf(names, current)
  if type(getPackageInfo) == "function" then
    for _, name in ipairs(names) do
      local ok, v = pcall(getPackageInfo, name, "version")
      if ok and v and v ~= "" then return v end
    end
  end
  if current then
    local ok, v = pcall(current)
    if ok and v and v ~= "" then return tostring(v) end
  end
end

function CKMudUpdate(pkg, asset, current)
  if type(downloadFile) ~= "function" or type(installPackage) ~= "function" then
    return say("yellow", pkg .. ": update it from the client's own package list")
  end
  asset = asset or (pkg .. ".mpackage")
  local file = getMudletHomeDir() .. "/" .. pkg .. "-update.mpackage"
  -- an .xml package is named after its file, so it keeps its own name, in a folder of its own
  local xmlName = asset:match("^(.-)%.xml$")
  if xmlName then
    local dir = getMudletHomeDir() .. "/" .. pkg .. "-update"
    if lfs and lfs.mkdir then lfs.mkdir(dir) end
    file = dir .. "/" .. asset
  end
  local url = CKMudUpdate_RELEASES .. asset
  local names = { pkg, xmlName }
  for _, old in ipairs(CKMudUpdate_LEGACY[pkg] or {}) do names[#names + 1] = old end
  local installedNames = {}
  if type(getPackages) == "function" then
    local listed = {}
    for _, name in ipairs(getPackages()) do listed[name] = true end
    for _, name in ipairs(names) do if listed[name] then installedNames[#installedNames + 1] = name end end
  end
  local before = versionOf(installedNames, current)
  local done, failed
  local function forget()
    killAnonymousEventHandler(done)
    killAnonymousEventHandler(failed)
  end
  done = registerAnonymousEventHandler("sysDownloadDone", function(_, path)
    if path ~= file then return end
    forget()
    -- never swap a newer copy (a local build) for an older release
    local got = downloadedVersion(file)
    if before and got and older(got, before) then
      os.remove(file)
      return say("yellow", "The latest " .. pkg .. " release is " .. got .. ", older than yours (" .. before .. "); keeping " .. before)
    end
    -- from a timer, so it doesn't run inside the package it is removing
    tempTimer(0, function()
      local installed = {}
      for _, name in ipairs(getPackages()) do installed[name] = true end
      for _, name in ipairs(names) do
        if installed[name] then installed[name] = nil; uninstallPackage(name) end
      end
      installPackage(file)
      -- a moment later: an .xml package sets its own version once it's installed
      tempTimer(2, function()
        local after = versionOf({ xmlName or pkg }, current)
        if before and after and before == after then
          say("green", pkg .. " is already the latest: " .. after .. " (installed again)")
        elseif before and after then
          say("green", pkg .. " updated: " .. before .. " -> " .. after)
        else
          say("green", pkg .. " updated" .. (after and (" to " .. after) or "") .. (before and (" (was " .. before .. ")") or ""))
        end
      end)
      tempTimer(5, function() os.remove(file) end)
    end)
  end)
  failed = registerAnonymousEventHandler("sysDownloadError", function(_, err, path)
    if path and path ~= file then return end
    forget()
    say("red", "Couldn't download " .. pkg .. " (" .. tostring(err) .. "); the installed copy is unchanged")
  end)
  say("cyan", "Downloading the latest " .. pkg .. (before and (" (you have " .. before .. ")") or "") .. "...")
  downloadFile(file, url)
end
