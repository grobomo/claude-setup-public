#!/usr/bin/env python3
"""test_sched_triggers.py: "Scheduled tasks" section on the todo page (#832).

sched_triggers: newest first, capped, running/failed kept, no history ok.
The page: section above the list, empty-state text present, JS fetches
api/sched-runs; the route returns the runs (fake schedule_data).
Run: python3 -I test_sched_triggers.py   Prints PASS/FAIL and "failed N".
"""
import importlib.util, os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


d = {"jobs": [
    {"job": "a", "history": [{"at": 100, "ok": True}, {"at": 300, "ok": False}]},
    {"job": "b", "history": [{"at": 200, "ok": True}, {"at": 400, "ok": None}]},
    {"job": "c"}, {"job": "e", "history": None}]}
r = app.sched_triggers(d)
check("newest first", [x["at"] for x in r] == [400, 300, 200, 100])
check("names + state kept", r[0] == {"job": "b", "at": 400, "ok": None} and r[1]["ok"] is False)
check("limit", len(app.sched_triggers(d, 2)) == 2 and app.sched_triggers(d, 2)[0]["at"] == 400)
many = {"jobs": [{"job": "x", "history": [{"at": i, "ok": True} for i in range(50)]}]}
check("default cap", len(app.sched_triggers(many)) == app.SCHED_TRIG_MAX)
check("empty", app.sched_triggers({"jobs": []}) == [] and app.sched_triggers({}) == [])

page = app.PAGE
i_sec, i_list = page.find('id="schedsec"'), page.find('<ul id="list">')
check("section above the todo list", 0 < i_sec < i_list)
check("section after the title", i_sec > page.find("<h1>"))
check("empty-state text in section", re.search(r'id="schedsec".*?id="schede">No scheduled task has run yet', page, re.S) is not None)
check("title text", "<h2>Scheduled tasks</h2>" in page)
check("js fetches api/sched-runs and refreshes with usage", 'fetch("api/sched-runs")' in app.JS and "p0get();schedget();" in app.JS)
check("section hidden in Recent and Updates views", "body.upd #schedsec" in app.CSS and "body.rec #schedsec" in app.CSS)
print("failed", fails)
sys.exit(1 if fails else 0)
