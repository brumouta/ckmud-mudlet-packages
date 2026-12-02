#!/usr/bin/env python3
"""Check Mudlet package XML against what the CKMud client can import and run.

Usage:
    python3 tools/plugin_check.py dist/plugins/*.xml     # or any .xml / .mpackage

Two parts:
  1. The client's import rules (its package-import.cjs and package-regex.cjs, client v491, read
     2026-12-02): XML trigger/alias/script flags it doesn't support, PCRE it refuses, Lua syntax
     (luac5.1 -p when it's installed).
  2. Lua the client's sandbox doesn't have (docs: Plugin API): os, io (except io.exists), require,
     load/loadfile/dofile, raiseEvent, Geyser and the other GUI calls, HTTP downloads.
     Plain-text scan, so a hit inside a comment or a string counts too. A plugin build that shims
     something (os.time, io.open...) lists it in ALLOW.

Exit status 1 if any file has an issue.
"""
import os
import re
import subprocess
import sys
import tempfile
import zipfile
import xml.etree.ElementTree as ET

TRIGGER_FLAGS = ["isMultiline", "isPerlSlashGOption", "isColorizerTrigger", "isFilterTrigger",
                 "isSoundTrigger", "isColorTrigger", "isTempTrigger"]
# package-regex.cjs: patterns the client refuses outright
PCRE = re.compile(r"\(\?[A-Za-z<\-]|\\[AKRGQEhHVvazZCeXNgkpP]|\(\?>|(?:\+|\*|\?|\})\+")

# Lua the sandbox doesn't have. Each entry: (regex, what).
MISSING = [
    (r"\bos\.\w+", "os library"),
    (r"\bio\.(?!exists\b)\w+", "io library (only io.exists)"),
    (r"(?<![.:\w])require\s*[\"'(]", "require"),
    (r"(?<![.:\w])(?:loadfile|dofile|loadstring|load)\s*\(", "load/loadfile/dofile"),
    (r"(?<![.:\w])raiseEvent\s*\(", "raiseEvent"),
    (r"\bGeyser\b|(?<![.:\w])(?:createMiniConsole|createLabel|createButton|createGauge|setBackgroundColor|"
     r"setLabelClickCallback|showWindow|hideWindow|openUserWindow|setMiniConsoleFontSize)\s*\(", "GUI (Geyser, windows, labels)"),
    (r"(?<![.:\w])(?:downloadFile|getHTTP|postHTTP|putHTTP|deleteHTTP|installPackage|uninstallPackage|"
     r"openUrl|openWebPage)\s*\(", "network / package install"),
    (r"(?<![.:\w])(?:tempTrigger|tempAlias|killAlias|tempLineTrigger|tempBeginOfLineTrigger|tempExactMatchTrigger|"
     r"tempKey|selectString|selectCurrentLine|replace|creplaceLine|insertText|cinsertText|moveCursor|setFgColor|"
     r"setBgColor|echoLink|cechoLink|decho|hecho|setTriggerStayOpen|getCurrentLine|getLineNumber|feedTriggers|"
     r"getMudletVersion|setPackageInfo|getPackages|registerNamedTimer|deleteNamedTimer|stopNamedTimer|"
     r"resumeNamedTimer|deleteLine|sendAll|display|alert|spairs|getConnectionInfo|getConfig|getModules|"
     r"uninstallModule|clearWindow)\s*\(|\b(?:string\.split|string\.trim|string\.starts|string\.ends|"
     r"table\.contains|table\.size|table\.keys|table\.index_of|table\.deepcopy|table\.is_empty)\b", "Mudlet-only call"),
    (r"(?<![.:\w])(?:enableTrigger|disableTrigger|enableAlias|disableAlias|permRegexTrigger|permAlias|"
     r"permTimer|exists)\s*\(", "trigger/alias editing by name"),
]


def text_of(node, name):
    c = node.find(name)
    return (c.text or "") if c is not None else ""


def lua_syntax(code):
    luac = next((c for c in ("luac5.1", "luac-5.1") if subprocess.run(["which", c], capture_output=True).returncode == 0), None)
    if not luac or not code.strip():
        return None
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False, encoding="utf-8") as f:
        f.write(code)
    try:
        r = subprocess.run([luac, "-p", f.name], capture_output=True, text=True)
        return r.stderr.strip().replace(f.name, "") if r.returncode else None
    finally:
        os.unlink(f.name)


def strip_comments(code):
    code = re.sub(r"--\[(=*)\[.*?\]\1\]", "", code, flags=re.S)
    return re.sub(r"--[^\n]*", "", code)


def check_xml(xml, allow=()):
    """Issues for one Mudlet package XML string, as a list of strings."""
    issues = []
    root = ET.fromstring(xml.encode("utf-8") if isinstance(xml, str) else xml)
    if root.tag != "MudletPackage":
        return ["not a MudletPackage"]
    lua = []
    kinds = {"TriggerPackage": "trigger", "AliasPackage": "alias", "ScriptPackage": "script",
             "TimerPackage": "timer", "KeyPackage": "key", "ActionPackage": "action"}

    def visit(node, kind):
        name = text_of(node, "name") or "Unnamed"
        folder = node.get("isFolder") == "yes" or node.tag.endswith("Group")
        code = text_of(node, "script")
        if code.strip():
            err = lua_syntax(code)
            if err:
                issues.append(f"{kind} {name}: Lua syntax: {err}")
            lua.append((f"{kind} {name}", code))
        if kind == "trigger":
            for flag in TRIGGER_FLAGS:
                if node.get(flag) == "yes":
                    issues.append(f"trigger {name}: {flag}")
            if int(text_of(node, "mStayOpen") or 0) or int(text_of(node, "conditonLineDelta") or 0):
                issues.append(f"trigger {name}: multi-line window")
            if text_of(node, "mCommand").strip():
                issues.append(f"trigger {name}: command field")
            plist, tlist = node.find("regexCodeList"), node.find("regexCodePropertyList")
            pats = [p.text or "" for p in (list(plist) if plist is not None else [])]
            types = [int(t.text) for t in (list(tlist) if tlist is not None else [])]
            if len(pats) != len(types):
                issues.append(f"trigger {name}: pattern type list incomplete")
            for p, t in zip(pats, types):
                if t not in (0, 1, 2, 3):
                    issues.append(f"trigger {name}: pattern type {t}")
                if t == 1 and PCRE.search(p):
                    issues.append(f"trigger {name}: PCRE the client refuses: {p}")
            if folder and (code.strip() or pats):
                issues.append(f"trigger folder {name}: conditions or script")
        elif kind == "alias":
            if text_of(node, "command").strip():
                issues.append(f"alias {name}: command field")
            if folder and code.strip():
                issues.append(f"alias folder {name}: script")
            if not folder and PCRE.search(text_of(node, "regex")):
                issues.append(f"alias {name}: PCRE the client refuses: {text_of(node, 'regex')}")
        elif kind == "script":
            ev = node.find("eventHandlerList")
            if ev is not None and len(ev):
                issues.append(f"script {name}: script-editor event bindings")
        elif not folder:
            issues.append(f"{kind} {name}: {kind}s aren't supported")
        for c in node:
            if re.match(r"^(Trigger|Alias|Script|Timer|Key|Action)(Group)?$", c.tag):
                visit(c, kind)

    for section in root:
        kind = kinds.get(section.tag)
        if kind:
            for node in section:
                visit(node, kind)
        elif len(section):
            issues.append(f"section {section.tag} isn't supported")

    for where, code in lua:
        body = strip_comments(code)
        # a package's own local function load() / exists() isn't the missing global
        own = set(re.findall(r"\blocal\s+function\s+(\w+)|\blocal\s+(\w+)\s*=", body))
        own = {a or b for a, b in own}
        # behind a check: type(x) == "function", rawget(_G, "x"), `if x then x(...)`
        own |= set(re.findall(r"type\s*\(\s*([\w.]+)\s*\)", body)) | set(re.findall(r"rawget\s*\(\s*_G\s*,\s*[\"'](\w+)", body))
        own |= set(re.findall(r"\bif\s+([\w.]+)\s+then\s+\1\s*\(", body))
        for rx, what in MISSING:
            hits = {m.group(0).strip() for m in re.finditer(rx, body)} - set(allow)
            hits = sorted(h for h in hits if re.sub(r"\s*\($", "", h) not in own)
            hits = [h for h in hits if re.sub(r"\s*\($", "", h) not in allow]
            if hits:
                issues.append(f"{where}: {what}: {', '.join(hits)}")
    return issues


def read(path):
    if path.endswith(".mpackage"):
        with zipfile.ZipFile(path) as z:
            names = [n for n in z.namelist() if n.endswith(".xml") and "/" not in n]
            return z.read(names[0]).decode("utf-8")
    with open(path, encoding="utf-8") as f:
        return f.read()


def main(paths):
    bad = 0
    for p in paths:
        issues = check_xml(read(p))
        print(("ISSUES " if issues else "OK     ") + os.path.basename(p))
        for i in issues:
            print("    - " + i)
        bad += bool(issues)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
