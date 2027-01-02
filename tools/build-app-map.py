#!/usr/bin/env python3
"""build-app-map.py [--check] (#4812): write the app map the watchdog walks.

Areas come from two places, so a new app area joins the map by itself:
 1. every GET route `p == "/x"` / `p.startswith("/x/")` in do_GET of
    modules/comms-app/serve-comms-app.py (kind page, api, asset, wiki);
 2. modules/comms-app/app-map-extra.json: areas a route scan cannot
    see (issue details, receptionist chat, buttons and forms).
Output: modules/comms-app/app-map.json, sorted by id (stable cursor).
--check: exit 1 if the committed map differs from a fresh build.
"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from atomic_write import write_atomic  # noqa: E402

ROOT = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "modules/comms-app/serve-comms-app.py")
EXTRA = os.path.join(ROOT, "modules/comms-app/app-map-extra.json")
OUT = os.path.join(ROOT, "modules/comms-app/app-map.json")
# "if p == "/x"" and "if p.startswith("/x/")" (#4830: the old pattern
# needed a space after p, so startswith routes never matched).
ROUTE = re.compile(r'if p(?: (==) ?|(\.startswith)\()\(?"(/[^"]*)"')


def kind_of(path):
    if path.startswith("/api/"):
        return "api"
    if path.endswith((".js", ".css", ".jpg")) or path == "/live.json":
        return "asset"
    if path.startswith("/wiki/"):
        return "wiki"
    return "page"


def scan(text):
    """Routes of do_GET only (stops at do_POST)."""
    body = text.split("def do_GET", 1)[1].split("def do_POST", 1)[0]
    areas = {}
    for m in ROUTE.finditer(body):
        path = m.group(3)
        if path == "/login":
            continue
        areas[path] = {"id": path, "path": path, "kind": kind_of(path),
                       "source": "route"}
        if m.group(2):
            areas[path]["prefix"] = True
    return areas


def build(src_text, extra):
    areas = scan(src_text)
    for e in extra:
        areas[e["id"]] = dict(e, source="extra")
    return sorted(areas.values(), key=lambda a: a["id"])


def main(argv):
    with open(SRC, encoding="utf-8") as f:
        text = f.read()
    with open(EXTRA, encoding="utf-8") as f:
        extra = json.load(f)
    out = json.dumps({"areas": build(text, extra)}, indent=1) + "\n"
    if "--check" in argv:
        have = open(OUT, encoding="utf-8").read() if os.path.exists(OUT) else ""
        if have != out:
            print("app-map.json is stale: run tools/build-app-map.py")
            return 1
        return 0
    write_atomic(OUT, out)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
