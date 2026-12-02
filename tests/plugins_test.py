#!/usr/bin/env python3
"""Run every built plugin (dist/plugins/*.xml) in tests/plugin_sandbox.lua, a stand-in for the
CKMud client's Lua sandbox, under Lua 5.1 and Lua 5.4 (the client's browser runtime is Lua 5.3).

    python3 tools/build_plugins.py && python3 tests/plugins_test.py

Alias regexes are matched here in Python (close to the client's JavaScript RegExp for ours), and
the sandbox gets the results, so the Help/Stop buttons run the real alias scripts.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLUGINS = os.path.join(ROOT, "dist", "plugins")
SANDBOX = os.path.join(ROOT, "tests", "plugin_sandbox.lua")


def lua(value):
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return repr(value)
    if isinstance(value, str):
        out = []
        for b in value.encode("utf-8"):
            c = chr(b)
            out.append(c if 32 <= b < 127 and c not in '"\\' else "\\%03d" % b)
        return '"' + "".join(out) + '"'
    if isinstance(value, list):
        return "{ " + ", ".join(lua(v) for v in value) + " }"
    if isinstance(value, dict):
        return "{ " + ", ".join(f"[{lua(k)}] = {lua(v)}" for k, v in value.items()) + " }"
    raise TypeError(value)


def text(node, name):
    c = node.find(name)
    return (c.text or "") if c is not None else ""


def parts(path):
    root = ET.parse(path).getroot()
    scripts, aliases, triggers = [], [], []
    for s in root.iter("Script"):
        if s.get("isActive") == "yes" and text(s, "script").strip():
            scripts.append([text(s, "name"), text(s, "script")])
    for a in root.iter("Alias"):
        if a.get("isFolder") != "yes":
            aliases.append({"name": text(a, "name"), "code": text(a, "script"), "regex": text(a, "regex")})
    for t in root.iter("Trigger"):
        pats = [p.text or "" for p in t.find("regexCodeList")] if t.find("regexCodeList") is not None else []
        triggers.append({"name": text(t, "name"), "code": text(t, "script"), "patterns": pats})
    return scripts, aliases, triggers


def expand(aliases, command):
    for i, a in enumerate(aliases, 1):
        m = re.match(a["regex"], command)
        if m:
            return [i, [m.group(0)] + [g if g is not None else "" for g in m.groups()]]
    return None


def main():
    luas = [l for l in ("lua5.1", "lua5.4", "lua") if shutil.which(l)]
    if "lua5.4" in luas and "lua" in luas:
        luas.remove("lua")
    if not luas:
        print("SKIP plugins (no lua)")
        return 0
    index = {e["id"]: e for e in json.load(open(os.path.join(PLUGINS, "index.json")))}
    failed = 0
    for pid, entry in sorted(index.items()):
        manifest = json.load(open(os.path.join(ROOT, "packages", entry["package"], "package.json")))
        p = manifest["plugin"]
        scripts, aliases, triggers = parts(os.path.join(PLUGINS, pid + ".xml"))
        commands = [c for c in (p.get("help"), p.get("stop")) + tuple(a[1] for a in p.get("actions", [])) if c]
        spec = {
            "name": pid, "id": pid, "version": entry["version"],
            "scripts": scripts,
            "aliases": [[a["name"], a["code"]] for a in aliases],
            "triggers": [[t["name"], t["code"]] for t in triggers],
            "lineTriggers": [[t["name"], t["code"]] for t in triggers if t["patterns"] == ["^.*$"]],
            "control": [] if p.get("custom") else p.get("control", []),
            "stop": p.get("stop"),
            "expand": {c: expand(aliases, c) for c in commands if expand(aliases, c)},
        }
        for c in commands:
            if not p.get("custom") and not expand(aliases, c):
                print(f"FAIL {pid}: {c!r} matches none of its aliases")
                failed += 1
        with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False, encoding="utf-8") as f:
            f.write("return " + lua(spec) + "\n")
        try:
            for interp in luas:
                r = subprocess.run([interp, SANDBOX, f.name], capture_output=True, text=True, cwd=ROOT)
                bad = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
                if r.returncode or bad:
                    failed += 1
                    print(f"FAIL {pid} ({interp})")
                    for l in (bad or r.stdout.splitlines()[-5:]) + r.stderr.splitlines()[-5:]:
                        print("    " + l)
                else:
                    n = sum(1 for l in r.stdout.splitlines() if l.startswith("ok"))
                    print(f"ok   {pid} ({interp}, {n} checks)")
        finally:
            os.unlink(f.name)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
