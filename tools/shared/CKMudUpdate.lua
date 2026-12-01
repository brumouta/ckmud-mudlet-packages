-- CKMudUpdate("<Package>"[, "<asset>"]): the `<prefix> update` command of every package in
-- brumouta/ckmud-mudlet-packages. Downloads the package's .mpackage (or the release asset named,
-- e.g. "gumshoe.xml") from the latest release first and only then swaps it in, so a failed
-- download (offline, or the repo not public yet) leaves the installed copy alone. tools/build.py
-- adds this file to every package.
CKMudUpdate_RELEASES = "https://github.com/brumouta/ckmud-mudlet-packages/releases/latest/download/"
-- Names older copies were installed under: uninstalled too, so the update doesn't leave two copies
CKMudUpdate_LEGACY = { DataLords2 = { "dl2" }, Gumshoe = { "gumshoe" } }

local function say(color, msg) cecho("\n<" .. color .. ">[update] <white>" .. msg .. "\n") end

function CKMudUpdate(pkg, asset)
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
  local done, failed
  local function forget()
    killAnonymousEventHandler(done)
    killAnonymousEventHandler(failed)
  end
  done = registerAnonymousEventHandler("sysDownloadDone", function(_, path)
    if path ~= file then return end
    forget()
    -- from a timer, so it doesn't run inside the package it is removing
    tempTimer(0, function()
      local installed = {}
      for _, name in ipairs(getPackages()) do installed[name] = true end
      local names = { pkg, xmlName }
      for _, old in ipairs(CKMudUpdate_LEGACY[pkg] or {}) do names[#names + 1] = old end
      for _, name in ipairs(names) do
        if installed[name] then installed[name] = nil; uninstallPackage(name) end
      end
      installPackage(file)
      local version = type(getPackageInfo) == "function" and getPackageInfo(xmlName or pkg, "version") or nil
      say("green", pkg .. " updated" .. ((version and version ~= "") and (" to " .. version) or ""))
      tempTimer(5, function() os.remove(file) end)
    end)
  end)
  failed = registerAnonymousEventHandler("sysDownloadError", function(_, err, path)
    if path and path ~= file then return end
    forget()
    say("red", "Couldn't download " .. pkg .. " (" .. tostring(err) .. "); the installed copy is unchanged")
  end)
  say("cyan", "Downloading the latest " .. pkg .. "...")
  downloadFile(file, url)
end
