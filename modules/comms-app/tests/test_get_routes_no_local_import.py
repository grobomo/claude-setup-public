#!/usr/bin/env python3
"""test_get_routes_no_local_import.py: #3816 (part of #1728).

A local `import urllib.parse` inside do_GET makes `urllib` a local name
for the whole method, so GET /api/alerts-new (which runs earlier)
fails with UnboundLocalError -> 500. Checks:
 1. ast: no method of the handler class imports a module the file
    already imports at module level.
 2. a test server answers 200 + JSON with "events" for
    /api/alerts-new?since=, and no 500 for /api/wiki-comments?page=x.md.
Run: python3 -I modules/comms-app/tests/test_get_routes_no_local_import.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import ast, http.client, importlib.util, json, os, sys, tempfile, threading, shutil, atexit
import http.server

H = os.path.dirname(os.path.abspath(__file__))
SRC = os.environ.get("SRC") or os.path.join(H, "..", "serve-comms-app.py")
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def mods(node):
    out = set()
    for n in ast.walk(node):
        if isinstance(n, ast.Import):
            out |= {a.name for a in n.names}
        elif isinstance(n, ast.ImportFrom) and n.module:
            out.add(n.module)
    return out


tree = ast.parse(open(SRC).read())
top = set()
for n in tree.body:
    if isinstance(n, (ast.Import, ast.ImportFrom)):
        top |= mods(n)
dups = []
for c in [n for n in tree.body if isinstance(n, ast.ClassDef)]:
    for f in [n for n in c.body if isinstance(n, ast.FunctionDef)]:
        for m in sorted(mods(f) & top):
            dups.append("%s.%s imports %s" % (c.name, f.name, m))
check("no handler method re-imports a module-level import" +
      ("" if not dups else ": " + "; ".join(dups)), not dups)

tmp = tempfile.mkdtemp()
atexit.register(shutil.rmtree, tmp, True)
os.environ.update({"COMMS_REPO": "o/r", "STATE_DIR": tmp, "GH": "true"})
s = importlib.util.spec_from_file_location("m", SRC)
m = importlib.util.module_from_spec(s)
s.loader.exec_module(m)
m.LOGIN.enabled = False
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), m.H)
threading.Thread(target=srv.serve_forever, daemon=True).start()


def get(path):
    c = http.client.HTTPConnection("127.0.0.1", srv.server_port, timeout=20)
    c.request("GET", path)
    r = c.getresponse()
    return r.status, r.read().decode()


st, body = get("/api/alerts-new?since=")
try:
    ok = st == 200 and "events" in json.loads(body)
except ValueError:
    ok = False
check("GET /api/alerts-new?since= -> 200 with events (got %s)" % st, ok)
st, _ = get("/api/wiki-comments?page=x.md")
check("GET /api/wiki-comments?page=x.md is not 500 (got %s)" % st, st != 500)
srv.shutdown()
print("failed %d" % fails)
sys.exit(1 if fails else 0)
