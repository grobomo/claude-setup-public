#!/usr/bin/env python3
"""test_sched_triggers.py: "Scheduled tasks" section on the todo page (#832).

sched_triggers: one row per run, frequent jobs summarised, capped.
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
    {"job": "a", "history": [{"at": 100000, "ok": True}, {"at": 300000, "ok": False}]},
    {"job": "b", "history": [{"at": 200000, "ok": True}, {"at": 400000, "ok": None}]},
    {"job": "c"}, {"job": "e", "history": None}]}
r = app.sched_triggers(d)["runs"]
check("one row per run, newest first", [x["at"] for x in r] == [400000, 300000, 200000, 100000])
check("names + state kept", r[0] == {"job": "b", "at": 400000, "ok": None} and r[1]["ok"] is False)
check("limit", len(app.sched_triggers(d, 1)["runs"]) == 1 and app.sched_triggers(d, 1)["runs"][0]["at"] == 400000)
many = {"jobs": [{"job": "j%d" % i, "history": [{"at": 1000 * i, "ok": True}]} for i in range(30)]}
check("default cap", len(app.sched_triggers(many)["runs"]) == app.SCHED_TRIG_MAX)
check("empty", app.sched_triggers({"jobs": []}) == {"runs": [], "frequent": 0, "failed": 0, "last": 0} and app.sched_triggers({})["runs"] == [])

# real shape: a job every minute (20 starts) must not hide the daily job
now = 1_000_000
real = {"jobs": [
    {"job": "run-health-checks", "history": [{"at": now - 60 * i, "ok": True} for i in range(20)]},
    {"job": "security-digest", "history": [{"at": now - 86400 * i - 5000, "ok": True} for i in range(3)]},
    {"job": "no-history"}]}
x = app.sched_triggers(real)
check("every daily run shown, frequent runs not", [y["job"] for y in x["runs"]] == ["security-digest"] * 3)
check("frequent job counted with its last start", x["frequent"] == 1 and x["failed"] == 0 and x["last"] == now)
real["jobs"][0]["history"][0]["ok"] = False
x = app.sched_triggers(real)
check("frequent job whose last run failed is shown", [y["job"] for y in x["runs"]] == ["run-health-checks"] + ["security-digest"] * 3 and x["failed"] == 1 and x["frequent"] == 1)
real["jobs"][0]["history"][0]["ok"] = None
check("frequent job still running stays hidden", [y["job"] for y in app.sched_triggers(real)["runs"]] == ["security-digest"] * 3)
check("page shows a summary line", "frequent job" in app.JS and "all ok" in app.JS and ", last " in app.JS)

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
