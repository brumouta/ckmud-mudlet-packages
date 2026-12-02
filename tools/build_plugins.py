#!/usr/bin/env python3
"""Build CKMud client plugins from the packages: dist/plugins/<id>.xml, plus dist/plugins/index.json.

Usage:
    python3 tools/build_plugins.py              # every package with a "plugin" block
    python3 tools/build_plugins.py MoroQuest    # just one

A plugin is the package's own Mudlet XML (its triggers, aliases and scripts, which the CKMud client
imports as they are) with two scripts added: tools/plugin/client_head.lua first (os.time, io.open,
tempTrigger and the other Mudlet calls the client's sandbox lacks) and tools/plugin/client_tail.lua
last (mud.plugin.register: the Plugins card with Help/Stop, and plugin control before walking or
fighting). Mudlet's CKMud update script is left out: the client updates plugins itself.

package.json "plugin" block:
  id        stable lowercase id (catalog and client identity; never change it)
  name      the name players see (unique across CKMud's community and official plugins)
  help      the command that lists the package's commands, e.g. "moro help"
  stop      optional: the command that stops it ("Stop" button, and when control is lost)
  control   [] or ["movement"] or ["movement", "combat"]: claimed before the first command
  free      optional: more Lua patterns for commands that go out without control (look, score,
            uptime and the like already do; see client_tail.lua)
  actions   optional: [[label, command], ...] extra dashboard buttons
  commands  optional: [[command, description], ...] for the help panel (default: just `help`)
  description optional: the catalog description (default: the package description, shortened)
  summary   optional: the help summary (default: the package description, shortened)
  omit      optional: {"scripts": [...], "aliases": [...]} left out of the plugin (e.g. GUI windows)
  allow     optional: names tools/plugin_check.py flags that the package only uses behind a check
            (e.g. "Geyser" when the window code first tests that Geyser is there)
  custom    a folder next to the package with its own head.lua/tail.lua (Gumshoe): built with
            tools/plugin/build-plugin.cjs instead
"""
import hashlib
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build  # noqa: E402
import plugin_check  # noqa: E402

ROOT = build.ROOT
OUT = os.path.join(build.DIST, "plugins")
TOOLS = os.path.join(ROOT, "tools", "plugin")
ID = re.compile(r"^[a-z][a-z0-9-]{1,63}$")
PLUGIN_KEYS = {"id", "name", "help", "stop", "control", "actions", "commands", "summary", "omit", "custom", "allow", "free", "description"}
# What client_head.lua provides, so the check doesn't count it as missing
SHIMMED = {"os.time", "os.date", "os.clock", "io.open", "tempTrigger", "registerNamedTimer", "deleteNamedTimer",
           "stopNamedTimer", "resumeNamedTimer", "deleteLine", "sendAll", "cechoLink", "display", "alert"}
MAX = 3 * 1024 * 1024


def plain(text):
    """Markdown description -> one plain paragraph."""
    text = re.sub(r"^#.*$", "", text, flags=re.M)
    text = re.sub(r"\|.*\|", "", text)               # tables
    text = re.sub(r"[`*_]", "", text)
    return re.sub(r"\s+", " ", text).strip()


def shorten(text, limit):
    """At most `limit` UTF-8 bytes (what Lua's # counts), cut at a sentence end."""
    size = lambda s: len(s.encode("utf-8"))
    if size(text) <= limit:
        return text
    out = ""
    for sentence in re.split(r"(?<=[.!?])\s+", text):
        if size(out) + 1 + size(sentence) > limit:
            break
        out = (out + " " + sentence).strip()
    return out or text.encode("utf-8")[:limit - 3].decode("utf-8", "ignore") + "…"


def lua(value):
    """A Python value as a Lua literal."""
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return repr(value)
    if isinstance(value, str):
        return build.lua_str(value) if "\n" in value else '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(value, list):
        return "{ " + ", ".join(lua(v) for v in value) + " }"
    if isinstance(value, dict):
        return "{ " + ", ".join(f"{k} = {lua(v)}" for k, v in value.items()) + " }"
    raise TypeError(value)


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def check_plugin(name, p):
    unknown = set(p) - PLUGIN_KEYS
    if unknown:
        raise ValueError(f"{name}: plugin block uses {sorted(unknown)}, which build_plugins.py doesn't know")
    if not ID.match(p.get("id", "")):
        raise ValueError(f"{name}: plugin id must be 2-64 lower-case letters, digits and dashes, starting with a letter")
    if p.get("custom"):
        return
    for key in ("name", "help"):
        if not p.get(key):
            raise ValueError(f"{name}: plugin block needs {key}")
    if len(p["name"]) > 100:
        raise ValueError(f"{name}: plugin name is over 100 characters")
    if any(c not in ("movement", "combat") for c in p.get("control", [])):
        raise ValueError(f"{name}: control is movement and/or combat")


def build_custom(name, m, p):
    """Gumshoe and anything else with its own head.lua/tail.lua."""
    folder = os.path.join(build.PACKAGES, name, p["custom"])
    build.build(name)
    out = os.path.join(OUT, p["id"] + ".xml")
    subprocess.run(["node", os.path.join(TOOLS, "build-plugin.cjs"), "-o", out,
                    os.path.join(folder, "head.lua"), os.path.join(build.DIST, name + ".mpackage"),
                    os.path.join(folder, "tail.lua")], check=True, capture_output=True)
    xml = read(out)
    decl = xml[xml.rfind("mud.plugin.register"):][:4000]
    field = lambda k: (re.search(k + r"\s*=\s*(['\"])((?:\\.|(?!\1).)*)\1", decl) or [None, None, None])[2]
    return {"id": p["id"], "name": field("name") or name, "version": field("version") or m["version"],
            "description": field("description") or plain(m["description"])}


def build_one(name):
    pkg_dir, m = build.manifest(name)
    p = m.get("plugin")
    if not p:
        return None
    check_plugin(name, p)
    os.makedirs(OUT, exist_ok=True)
    if p.get("custom"):
        info = build_custom(name, m, p)
    else:
        description = shorten(plain(p.get("description") or m["description"]), 600)
        settings = {
            "id": p["id"], "name": p["name"], "version": m["version"], "description": description,
            "summary": p.get("summary") or description, "help": p["help"], "stop": p.get("stop"),
            "control": p.get("control", []), "free": p.get("free", []), "actions": p.get("actions", []),
            "commands": p.get("commands") or [[p["help"], "List every command"]],
        }
        head = {"name": "CKMud client compatibility", "code": read(os.path.join(TOOLS, "client_head.lua"))}
        tail = {"name": "CKMud plugin card",
                "code": "local PLUGIN = " + lua(settings) + "\n" + read(os.path.join(TOOLS, "client_tail.lua"))}
        omit = p.get("omit", {})
        _, xml = build.package_xml(name, before=[head], after=[tail], omit_scripts=omit.get("scripts", ()),
                                   omit_aliases=omit.get("aliases", ()), update=False)
        out = os.path.join(OUT, p["id"] + ".xml")
        with open(out, "w", encoding="utf-8") as f:
            f.write(xml)
        info = {k: settings[k] for k in ("id", "name", "version", "description")}
    data = open(os.path.join(OUT, p["id"] + ".xml"), "rb").read()
    if len(data) > MAX:
        raise ValueError(f"{name}: plugin is {len(data)} bytes, over the 3 MB limit")
    issues = [] if p.get("custom") else plugin_check.check_xml(data, allow=SHIMMED | set(p.get("allow", [])))
    info.update(package=name, size=len(data), sha256=hashlib.sha256(data).hexdigest(), issues=issues)
    print(f"plugin {p['id']}.xml  ({info['name']} v{info['version']}, {len(data)} bytes)"
          + ("" if not issues else "\n  " + "\n  ".join(issues)))
    return info


def main(names):
    if not names:
        names = sorted(d for d in os.listdir(build.PACKAGES) if os.path.isfile(os.path.join(build.PACKAGES, d, "package.json")))
    built = [i for i in (build_one(n) for n in names) if i]
    index = os.path.join(OUT, "index.json")
    old = {}
    if os.path.isfile(index):
        old = {e["id"]: e for e in json.load(open(index))}
    for i in built:
        old[i["id"]] = i
    with open(index, "w", encoding="utf-8") as f:
        json.dump(sorted(old.values(), key=lambda e: e["id"]), f, indent=2, ensure_ascii=False)
    bad = [i["id"] for i in built if i["issues"]]
    if bad:
        print("client issues in: " + ", ".join(bad))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
