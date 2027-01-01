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
# #4811: USAGE_ROW and hdrUrow moved to page_header.py (served in the page)
src += open(os.path.join(H, "..", "page_header.py")).read()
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
# #971: the browser asserts cannot run where there is no browser (exit 3,
# #694). These checks only keep each assert from being deleted or loosened;
# the real result is the CI run of status_row.
shots = open(os.path.join(H, "take-screenshots.py")).read()
sr = shots[shots.index("def status_row("):shots.index("def file_attach(")]
check("browser: first card top limit is 300 px", "if m[0] > 300:" in sr)
check("browser: banner not covered after a jump",
      sr.count("if c[0] < c[1] - 1:") == 2 and "scrollIntoView()" in sr
      and 'fail("#956 sticky bars cover the status banner: %r" % c)' in sr)
check("browser: banner not covered by the bar at the top",
      "#971 search bar covers the status banner" in sr)
check("browser: search hides the status block", "if v != [False, False]:" in sr)
check("#links a is a 44 px tap target (#1010)",
      re.search(r"#links a\{display:inline-block;min-height:44px;line-height:44px", src) is not None)
check("title bar and #sbar have no top padding, 8 px back for #956 (#1010)",
      "margin:0 -.5em;padding:2px .5em .4em}/* #1042: the 2px"in src and "body.hashelp.list h1" in src
      and "margin:0 -.5em;padding:0 .5em .2em}body.list.shide:not(.sup) #sbar" in src)
check("list page has no top body padding, the title is sticky anyway (#1042)",
      "body.list{padding-top:0}body.list h1{position:sticky" in src)
check("#usage has no vertical margin, the 44 px row is enough (#1042)",
      "opacity:.65;margin:0;color:inherit" in src)
check("title icons wrap and keep a 56 px gutter so ? never covers #new (#1042)",
      "padding-right:max(3.4em,56px)}body.list #hicons{flex:1 1 auto;flex-wrap:wrap" in src)

print("failed %d" % fails)
sys.exit(1 if fails else 0)
