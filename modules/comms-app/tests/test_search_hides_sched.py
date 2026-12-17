#!/usr/bin/env python3
"""test_search_hides_sched.py: search hides the Scheduled tasks box (#908).

No node here, so the page CSS and JS are checked as text; the browser
test is search_hides_sched in take-screenshots.py.
Run: python3 -I test_search_hides_sched.py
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


check("CSS hides #schedsec under body.srch",
      re.search(r"body\.srch #schedsec[^{}]*\{[^}]*display:none", src)
      is not None)
i = src.find("function filter(){")
body = src[i:i + 400]
check("filter() toggles body.srch from the trimmed search text",
      'classList.toggle("srch",!!$("sq").value.trim())' in body)
check("x button clears text and calls filter()",
      '$("sclr").onclick=function(){$("sq").value="";filter();' in src)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
