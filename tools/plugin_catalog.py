#!/usr/bin/env python3
"""Make the static CKMud plugin catalog (the site GitHub Pages serves) from dist/plugins/.

    python3 tools/build_plugins.py && python3 tools/plugin_catalog.py

Writes dist/site/:
  catalog.json                  {"version": 1, "format": "ckmud-catalog", "plugins": [...]}
  plugins/<id>-<version>.xml    one file per plugin; the version is in the name, so a new release
                                is a new URL and nothing stale is served from a cache
  index.html                    a short page for people who open the address in a browser

In the client: Plugins -> Browse plugin catalog -> Manage catalogs, add
https://brumouta.github.io/ckmud-mudlet-packages/catalog.json
"""
import html
import json
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLUGINS = os.path.join(ROOT, "dist", "plugins")
SITE = os.path.join(ROOT, "dist", "site")
BASE = os.environ.get("CATALOG_BASE", "https://brumouta.github.io/ckmud-mudlet-packages")
ID = re.compile(r"^[a-z][a-z0-9-]{1,63}$")


def entry(e):
    """One catalog entry, checked against the client's rules (plugin-catalog.cjs)."""
    problems = []
    if not ID.match(e["id"]):
        problems.append("id")
    if not 1 <= len(e["name"]) <= 100:
        problems.append("name over 100 characters")
    if not 1 <= len(e["version"]) <= 40:
        problems.append("version over 40 characters")
    if len(e["description"]) > 1500:
        problems.append("description over 1500 characters")
    if not 32 <= e["size"] <= 3 * 1024 * 1024:
        problems.append("size")
    if not re.fullmatch(r"[0-9a-f]{64}", e["sha256"]):
        problems.append("sha256")
    if e.get("issues"):
        problems.append("client issues: " + "; ".join(e["issues"]))
    if problems:
        raise ValueError(f"{e['id']}: " + ", ".join(problems))
    file = f"{e['id']}-{re.sub(r'[^A-Za-z0-9._-]', '_', e['version'])}.xml"
    return file, {
        "id": e["id"], "name": e["name"], "version": e["version"], "description": e["description"],
        "visibility": "public", "format": "xml", "size": e["size"], "sha256": e["sha256"],
        "downloadUrl": f"{BASE}/plugins/{file}",
    }


def main():
    index = json.load(open(os.path.join(PLUGINS, "index.json"), encoding="utf-8"))
    shutil.rmtree(SITE, ignore_errors=True)
    os.makedirs(os.path.join(SITE, "plugins"))
    plugins = []
    for e in sorted(index, key=lambda e: e["name"].lower()):
        file, item = entry(e)
        shutil.copyfile(os.path.join(PLUGINS, e["id"] + ".xml"), os.path.join(SITE, "plugins", file))
        plugins.append(item)
    if len(plugins) > 500:
        raise ValueError("a catalog holds at most 500 plugins")
    catalog = {"version": 1, "format": "ckmud-catalog", "plugins": plugins}
    with open(os.path.join(SITE, "catalog.json"), "w", encoding="utf-8") as f:
        json.dump(catalog, f, indent=2, ensure_ascii=False)
        f.write("\n")
    rows = "\n".join(f"<li><b>{html.escape(p['name'])}</b> {html.escape(p['version'])}: "
                     f"{html.escape(p['description'])}</li>" for p in plugins)
    with open(os.path.join(SITE, "index.html"), "w", encoding="utf-8") as f:
        f.write(f"""<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>CKMud plugin catalog</title>
<style>body{{font:16px/1.5 system-ui,sans-serif;max-width:46rem;margin:2rem auto;padding:0 1rem}}code{{word-break:break-all}}</style>
<h1>CKMud plugin catalog</h1>
<p>Plugins for the CKMud client, built from
<a href="https://github.com/brumouta/ckmud-mudlet-packages">ckmud-mudlet-packages</a>.
In the client open <b>Plugins &rarr; Browse plugin catalog &rarr; Manage catalogs</b> and add:</p>
<p><code>{html.escape(BASE)}/catalog.json</code></p>
<ul>
{rows}
</ul>
""")
    print(f"catalog: {len(plugins)} plugins in {os.path.relpath(SITE, ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
