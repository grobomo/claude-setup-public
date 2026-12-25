#!/usr/bin/env python3
"""test_sched_job_toggle.py: Scheduled tasks box (#2867): a report
run row with a jobs list gets a +/- button (aria-expanded) and one
line per job: "NAME ok", "NAME failed (exit N)", "NAME running".
Rows start open; a tap folds that row only; the "Expand status rows"
setting (cexp) does not touch these rows.

No node here, so JS and CSS are checked as text; the browser test
(fake api/sched-runs, open at load, hidden after one tap) is
sched_job_toggle in take-screenshots.py.
Run: python3 -I test_sched_job_toggle.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


i = src.find("function schedget(){")
get = src[i:src.find("\n", i)]
i = src.find("function schedjobs(li,x){")
fn = src[i:src.find("\n", i)]
check("schedget adds job lines only to rows with jobs",
      "if(x.jobs&&x.jobs.length)schedjobs(li,x)" in get)
check("job line texts: ok, failed (exit N), running",
      '"failed (exit "+j.exit+")"' in fn
      and 'j.result=="running"?"running":"ok"' in fn)
check("failed job line gets the bad style", 'el("div",f?"bad":""' in fn)
check("a native button with aria-expanded",
      'el("button","sjt")' in fn and 'b.type="button"' in fn
      and 'setAttribute("aria-expanded",o)' in fn)
check("button shows - when open, + when folded",
      'b.textContent=o?"-":"+"' in fn)
check("rows start open (fold only once tapped)",
      "var SCHX={}" in src and "set(!SCHX[k])" in fn)
check("a tap flips only this row",
      "b.onclick=function(){var o=w.hidden;SCHX[k]=!o;set(o)}" in fn)
m = re.search(r"function cexp\(\)\{[^\n]*", src)
check("Expand status rows setting leaves these rows alone",
      m is not None and "sjl" not in m.group(0)
      and "schedl" not in m.group(0))
check("CSS: folded lines hidden, failed line danger red",
      "#schedl .sjl[hidden]{display:none}" in src
      and "#schedl .sjl .bad{color:var(--danger-fg)}" in src)
check("CSS: button is a 44 px tap target",
      re.search(r"#schedl \.sjt\{[^}]*min-width:44px;min-height:44px",
                src) is not None)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
