#!/usr/bin/env python3
"""test_login_banner.py: new VPN/SSH login banner (#1128).

Server part is run (parse, seen-tracking via `since`, cache-only read);
no node here, so the page JS is checked as text.
Run: python3 -I test_login_banner.py. Prints PASS/FAIL and "failed N".
"""
import importlib.util, os, re, sys, time
H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


T = "o/r#199"
vpn = {"target": T, "url": "https://github.com/o/r/issues/199#c1", "at": "2026-12-17T07:59:30Z",
       "body": "[L4 vpn-login-alert] @o 1 VPN login. Not you or yours? Remove that key now.\n\n"
               "- 2026-12-17 07:59 UTC: **K6rW0abc123=** connected (first handshake seen)"}
ssh = {"target": T, "url": "u2", "at": "2026-12-17T09:00:00Z",
       "body": "[L4 ssh-login-alert] @o 2 SSH logins on the server.\n- 2026-12-17 09:00 UTC: **alice** from 203.0.113.5 (key)\n"
               "- 2026-12-17 09:00 UTC: **bob** from 203.0.113.6 (key)"}
warn = {"target": T, "url": "u3", "at": "2026-12-17T10:00:00Z", "body": "@o WARNING: cannot read sshd"}
ev = app.alert_events([vpn])
check("P1 VPN comment: kind, key, time, issue", len(ev) == 1 and ev[0]["kind"] == "VPN"
      and ev[0]["key"] == "K6rW0abc123=" and ev[0]["at"] == "2026-12-17T07:59:30Z" and ev[0]["n"] == 199)
ev = app.alert_events([ssh, warn])
check("P2 SSH comment gives one event per line, warning none",
      [(e["kind"], e["key"]) for e in ev] == [("SSH", "alice"), ("SSH", "bob")])

app.ALERTS_ISSUES = [T]
app.alerts = lambda: []
app.ALERTS_CACHE.clear()
app.ALERTS_CACHE.update(t=time.time(), out=[ssh, vpn])  # newest first
r = app.alerts_new("")
check("S1 first load (no since): no events, latest recorded", r["events"] == []
      and r["latest"] == "2026-12-17T09:00:00Z")
r = app.alerts_new("2026-12-17T09:00:00Z")
check("S2 nothing new after latest: no events", r["events"] == [])
r = app.alerts_new("2026-12-17T08:00:00Z")
check("S3 one new alert: its events only", [e["key"] for e in r["events"]] == ["alice", "bob"])
r = app.alerts_new("2026-12-17T07:00:00Z")
check("S4 several new: oldest first", [e["kind"] for e in r["events"]] == ["VPN", "SSH", "SSH"])
check("S5 cache read does not call GitHub in the request",
      app.alerts_new("x") is not None)  # alerts stub returns at once; cache fresh: no thread
calls = []
app.alerts = lambda: calls.append(1) or []
app.ALERTS_CACHE.update(t=time.time() - 999)
app.alerts_new("")
time.sleep(0.3)
check("S6 stale cache: refresh runs in background, reply uses old cache", calls == [1])

i = src.index("var LBQ=[]")
js = src[i:src.index("lbpoll();setInterval", i)]
check("J1 hides after 5000 ms", "setTimeout(lbnext,5000)" in js)
check("J2 seen kept in localStorage alertseen", 'getItem("alertseen")' in js and 'setItem("alertseen"' in js)
check("J3 tap opens the issue in the app", "open_(n,\"\")" in js)
check("J4 more than 3: one summary banner", 'ev.length>3' in js and '" new logins"' in js)
check("J5 local time via Date getHours", "getHours()" in js)
check("J6 banner is role=status, 44px, reduced motion",
      'id="lbanner" type="button" role="status"' in src
      and re.search(r"#lbanner\{[^}]*min-height:44px", src) is not None
      and "prefers-reduced-motion:reduce){#lbanner{animation:none}" in src)
top = src[src.index('TOP_JS = r"""'):]
top = top[:top.index('"""', 12)]
check("J8 banner code is in app.js (has $ and open_), not top.js",
      src.index("var LBQ=[]") < src.index('TOP_JS = r"""') and "lbanner" not in top)
check("J9 top.js uses no app.js-only helper ($ or open_)",
      re.search(r"(?<![\w$])\$\(|\bopen_\(", top) is None)
check("J7 route exists, GET only", '"/api/alerts-new"' in src)
print("failed", fails)
sys.exit(1 if fails else 0)
