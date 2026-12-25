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

# #2853: a run's label is kept; rows without one keep the unit name
lab = {"jobs": [{"job": "weekly-report", "history": [
    {"at": 50000, "ok": True, "label": "Report jobs (hourly and weekly)",
     "jobs": [{"name": "a", "result": "ok", "exit": 0}]},
    {"at": 40000, "ok": True, "label": "Report jobs (none due)", "jobs": []}]},
    {"job": "b", "history": [{"at": 30000, "ok": True}]}]}
lr = app.sched_triggers(lab)["runs"]
check("label kept on report rows", lr[0]["label"] == "Report jobs (hourly and weekly)" and lr[1]["label"] == "Report jobs (none due)")
check("#2864: jobs list kept, empty one too", lr[0]["jobs"] == [{"name": "a", "result": "ok", "exit": 0}] and lr[1]["jobs"] == [])
check("other rows: no label, no jobs, unit name", "label" not in lr[2] and "jobs" not in lr[2] and lr[2]["job"] == "b")
check("page shows label or job", "(x.label||x.job)" in app.JS)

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
# the JS is not run here (no node), so check every helper schedget calls is defined before it (#832: mk was undefined, the .catch hid it)
i0 = app.JS.find("function schedget(){")
body = app.JS[i0:app.JS.find("\n", i0)]
before = app.JS[:i0]
called = set(re.findall(r"(?<![\w.$])([A-Za-z_$][\w$]*)\(", body)) - {"function", "schedget", "if", "fetch", "Date", "Number", "then", "catch"}
called = {n for n in called if n in ("mk", "el", "$", "g") or re.search(r"function %s\(" % re.escape(n), app.JS)}
check("schedget uses el(), not mk()", "mk(" not in body and "el(" in body)
check("every helper schedget calls is defined before it", i0 > 0 and all(re.search(r"function %s\(|var %s=" % (re.escape(n), re.escape(n)), before) for n in called if n != "$") and ("$(" not in body or re.search(r"function \$\(|var \$=", before) is not None))
print("failed", fails)
sys.exit(1 if fails else 0)
