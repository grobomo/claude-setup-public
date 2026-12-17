#!/usr/bin/env python3
"""test_sched_box_scroll.py: Scheduled tasks box (#1119): oldest run
first, at most 8 rows then it scrolls, pinned to the newest run, the
frequent-jobs line below the scroll area.

No node here, so CSS and JS are checked as text; the browser test is
sched_box_scroll in take-screenshots.py.
Run: python3 -I test_sched_box_scroll.py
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


m = re.search(r"#schedl\{([^}]*)\}", src)
css = m.group(1) if m else ""
lh = re.search(r"line-height:([\d.]+em)", css)
check("#schedl has a fixed line-height in em", lh is not None)
check("#schedl max-height is 8 rows of that line-height",
      lh is not None and f"max-height:calc(8 * {lh.group(1)})" in css)
check("#schedl scrolls inside the box", "overflow-y:auto" in css)
check("#schedl rows stay one line",
      re.search(r"#schedl li\{[^}]*white-space:nowrap", src) is not None)
check("frequent line is a <p> after the list, not a row",
      '<ul id="schedl"></ul><p id="schedf" hidden></p>' in src)
i = src.find("function schedget(){")
body = src[i:src.find("\n", i)]
check("runs are listed oldest first (API order reversed)",
      "rs=(d.runs||[]).slice().reverse()" in body)
check("frequent text goes to #schedf, not into #schedl",
      'f=$("schedf")' in body and "ul.appendChild(f)" not in body)
check("list scrolls to the newest run after each load",
      "schedend();" in body)
check("no auto-scroll after the user scrolled up",
      "if(!SCHUP)ul.scrollTop=ul.scrollHeight" in src
      and "SCHUP=ul.scrollHeight-ul.scrollTop-ul.clientHeight>2" in src)
# #1187: the rebuild (ul.textContent="") resets scrollTop to 0, so the
# place must be saved before it and put back after the rows are added.
sv, clr = body.find("st=ul.scrollTop"), body.find('ul.textContent=""')
rs = body.find("if(up){ul.scrollTop=st")
add, end = body.find("ul.appendChild(li)"), body.find("schedend();")
check("scroll place saved before the list is cleared",
      -1 < sv < clr and "up=SCHUP" in body[:clr])
check("scroll place restored after the rows, before schedend()",
      -1 < add < rs < end)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
