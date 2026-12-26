import re, http.server, json, os, subprocess, sys, threading, calendar, time

T0 = 1800000000
def iso(t): return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t))
S = {"comments": [], "issues": [], "calls": []}

class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _send(self, o):
        b = json.dumps(o).encode(); self.send_response(200); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        p = self.path.split("?")[0]
        if p.endswith("/issues/1/comments"): return self._send(S["comments"])
        self._send([i for i in S["issues"] if i["state"] == "open"])
    def do_POST(self):
        o = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        S["calls"].append(("POST", self.path))
        if self.path.endswith("/issues/1/comments"):
            S["comments"].append({"id": 500 + len(S["comments"]), "body": o["body"], "updated_at": iso(T0)})
        if self.path.endswith("/issues"):
            S["issues"].append({"number": len(S["issues"]) + 10, "body": o["body"], "state": "open"})
        self._send({})
    def do_PATCH(self):
        o = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        n = int(self.path.rsplit("/", 1)[1])
        if "/issues/comments/" in self.path:
            for c in S["comments"]:
                if c["id"] == n: c["body"] = o["body"]; c["updated_at"] = iso(T0)
            S["calls"].append(("PATCH", self.path)); return self._send({})
        for i in S["issues"]:
            if i["number"] == n: i["state"] = o["state"]
        S["calls"].append(("PATCH", self.path)); self._send({})

srv = http.server.HTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()

def set_beats(**ages):
    keep = [c for c in S["comments"] if "<!-- last-checked -->" in c["body"]]
    S["comments"] = keep + [{"id": 100 + i, "body": "x <!-- beat:%s -->" % n, "updated_at": iso(T0 - a * 60)}
                            for i, (n, a) in enumerate(ages.items())]

def run():
    S["calls"].clear()
    env = dict(os.environ, GITHUB_TOKEN="t", GITHUB_REPOSITORY="o/r", BEAT_ISSUE="1",
               GITHUB_API="http://127.0.0.1:%d" % srv.server_port, GROUP_WATCH_NOW=str(T0))
    r = subprocess.run([sys.executable, "-I", "modules/deadman/github/check-beat-comments.py"],
                       env=env, capture_output=True, text=True)
    assert r.returncode == 0, r.stderr
    return r.stdout

def alerts(): return [c for c in S["calls"] if not c[1].endswith("/comments") and "/issues/comments/" not in c[1]]
def marks(): return [c for c in S["comments"] if "<!-- last-checked -->" in c["body"]]
def open_n(): return len([i for i in S["issues"] if i["state"] == "open"])
fails = []
def check(name, ok):
    if not ok: fails.append(name); print("FAIL:", name)

set_beats(a=5, b=10, c=44)
run(); check("all fresh: no alert", open_n() == 0 and alerts() == [])
set_beats(a=5, b=60, c=10)
run(); check("one stale: one alert", open_n() == 1 and "group-b" in S["issues"][0]["body"])
run(); check("second run: no duplicate", len(S["issues"]) == 1 and alerts() == [])
set_beats(a=5, b=6, c=10)
run(); check("recovery closes", open_n() == 0)
set_beats(a=50, b=60, c=100)
run(); check("all stale: one group-all", open_n() == 1 and "group-all" in S["issues"][-1]["body"])
run(); check("all stale twice: no duplicate", len(S["issues"]) == 2)
set_beats(a=1, b=2, c=3)
run(); check("group recovers", open_n() == 0)
# #3282: one last-checked comment, created once, edited each run, ignored by beats()
set_beats(a=1, b=2)
run(); check("first run creates one last-checked", len(marks()) == 1 and "last checked 2027" in marks()[0]["body"])
first = marks()[0]["id"]
run(); check("second run edits it, no second comment",
             len(marks()) == 1 and marks()[0]["id"] == first and any(c[0] == "PATCH" and "/comments/" in c[1] for c in S["calls"]))
set_beats(a=100, b=200)
run(); check("stale: still one mark", len(marks()) == 1 and open_n() == 1)
import importlib.util
sp = importlib.util.spec_from_file_location("cbc", "modules/deadman/github/check-beat-comments.py")
cbc = importlib.util.module_from_spec(sp); sp.loader.exec_module(cbc)
check("beats() ignores last-checked", cbc.beats(marks()) == {})
d = "modules/deadman/github/"
tpl = open(d + "group-watch.yml.template").read()
rd = open(d + "README.md").read()
m = re.search(r"python3 -I (\S+)", tpl)
check("template script path is in README copy step",
      bool(m) and "Copy `check-beat-comments.py` to `" + m.group(1) + "`" in rd)
check("template runs on ubuntu-slim", "runs-on: ubuntu-slim" in tpl)
print("FAIL" if fails else "OK")
sys.exit(1 if fails else 0)
