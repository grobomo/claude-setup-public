#!/usr/bin/env python3
"""test_status_row.py: usage, server and alarm lines fold into one row (#956).

No node here, so the page CSS and JS are checked as text; the browser
test is status_row in take-screenshots.py.
Run: python3 -I test_status_row.py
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


check("#usage is a button that controls #sdet",
      '<button id="usage" type="button" aria-expanded="false" aria-controls="sdet">' in src)
check("#sdet holds the stats link, server rows and the stop slot",
      re.search(r'<div id="sdet"><a id="ustats" href="stats">[^<]*</a>'
                r'<div id="vstat"></div><div id="stopslot"></div></div>', src)
      is not None)
check("CSS folds #sdet, #cstat and #schedsec unless body.sopen",
      "body.list:not(.sopen) #sdet,body.list:not(.sopen) #cstat,"
      "body.list:not(.sopen) #schedsec{display:none}" in src)
check("CSS hides #sdet and #cstat under body.srch",
      "body.srch #sdet,body.srch #cstat{display:none}" in src)
check("scroll-margin-top on the jump targets clears the sticky bars",
      re.search(r"#cstat,#sdet\{scroll-margin-top:calc\(var\(--hh[^}]*var\(--sh,0px\)\)\}", src)
      is not None)
check("no scroll-padding-top on html (it moved the page for sticky buttons, #196)",
      "scroll-padding-top" not in src)
check("the row shows an alarm count chip and a Stopped chip",
      '"Alarm "+n' in src and '"Stopped"' in src)
check("tap toggles and saves sopen",
      '$("usage").onclick=function(){SOP=!SOP;localStorage.setItem("sopen"' in src)
check("cstat() feeds the row",
      "ALR=A||null;STP=!!(d.stop&&d.stop.on);urow();" in src)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
