#!/bin/sh
# Run every test from the repo root: sh tests/run.sh
#   - Lua tests for the simple packages (tests/*_test.lua)
#   - every package builds
cd "$(dirname "$0")/.." || exit 1
status=0

for t in tests/*_test.lua; do
  if out=$(lua "$t" 2>&1); then
    echo "PASS  $t"
  else
    echo "FAIL  $t"; echo "$out" | tail -8; status=1
  fi
done

# every package builds (build.py stops on a missing file or a key it doesn't know)
if out=$(python3 tools/build.py 2>&1); then
  echo "PASS  build ($(echo "$out" | grep -c '^built') packages)"
else
  echo "FAIL  build"; echo "$out" | tail -8; status=1
fi
# Plugins for the CKMud client (one XML for Mudlet and the client): build from the package's
# mpackage plus packages/<Pkg>/<Pkg>-plugin/{head,tail}.lua, then run its test.lua in Lua 5.1
# (the client's Lua) against the built file
for dir in packages/*/*-plugin; do
  [ -f "$dir/test.lua" ] || continue
  pkg=$(basename "$(dirname "$dir")")
  if ! command -v node >/dev/null 2>&1 || ! command -v lua5.1 >/dev/null 2>&1; then
    echo "SKIP  $dir (needs node and lua5.1)"; continue
  fi
  xml="dist/$(echo "$pkg" | tr 'A-Z' 'a-z').xml"
  if ! out=$(python3 tools/build.py "$pkg" 2>&1 && node tools/plugin/build-plugin.cjs -o "$xml" "$dir/head.lua" "dist/$pkg.mpackage" "$dir/tail.lua" 2>&1); then
    echo "FAIL  $dir build"; echo "$out" | tail -8; status=1; continue
  fi
  if out=$(cd "$dir" && lua5.1 test.lua "$OLDPWD/$xml" 2>&1); then
    echo "PASS  $dir ($xml)"
  else
    echo "FAIL  $dir"; echo "$out" | grep -v "^ok " | tail -8; status=1
  fi
done

# Catalog plugins (tools/build_plugins.py): every package with a "plugin" block, run in a stand-in
# for the client's sandbox under Lua 5.1 and 5.4, then the static catalog (dist/site)
if command -v node >/dev/null 2>&1 && command -v lua >/dev/null 2>&1; then
  if out=$(python3 tools/build_plugins.py 2>&1 && python3 tests/plugins_test.py 2>&1 && python3 tools/plugin_catalog.py 2>&1); then
    echo "PASS  catalog plugins ($(echo "$out" | grep -c '^ok ') runs, $(echo "$out" | tail -1))"
  else
    echo "FAIL  catalog plugins"; echo "$out" | grep -v "^ok \|^plugin " | tail -12; status=1
  fi
else
  echo "SKIP  catalog plugins (needs node and lua)"
fi

# The plugin catalog service (catalog/): against stand-ins for ckmud.com and GitHub
if command -v node >/dev/null 2>&1; then
  if out=$(node catalog/test.mjs 2>&1); then echo "PASS  catalog/test.mjs"
  else echo "FAIL  catalog/test.mjs"; echo "$out" | tail -8; status=1; fi
else
  echo "SKIP  catalog/test.mjs (needs node)"
fi
exit $status
