#!/usr/bin/env python3
"""test_list_error_reply.py: an error reply is never the list (#796).

2026-12-16: live() stored a 401 JSON reply as the cached list and
show() died with "d.slice is not a function". No node here, so the
page JS is checked as text; the real run (401 once, poisoned cache)
is list_error_reply() in take-screenshots.py (browser check).
Run: python3 -I test_list_error_reply.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


i = src.index("function live()")
lv = src[i:src.index("function liveIssue", i)]
check("live() checks r.ok", 'if(!r.ok)throw new Error("list HTTP "' in lv)
check("live() skips a non-array reply", "if(!Array.isArray(d))return;" in lv)
check("live() compares with the validated cache", "j!=cl()" in lv)
i = src.index("function cl()")
cl = src[i:src.index("function load(", i)]
check("cl() removes a cache that is not an array",
      "Array.isArray(JSON.parse(c))" in cl and 'removeItem("list")' in cl)
i = src.index("function load(fresh)")
ld = src[i:src.index("// #133", i)]
check("load() reads the cache through cl()", 'var c=cl()' in ld)
check("load() ignores a non-array reply", "then(function(d){if(!Array.isArray(d))return;" in ld)
check("show() returns on a non-array", "function show(d){if(!Array.isArray(d))return;" in src)
check("no raw JSON.parse of the cached list left",
      'JSON.parse(localStorage.getItem("list")' not in src.replace(
          'vfcards(JSON.parse(localStorage.getItem("list")||"[]"))', ""))
print("failed", fails)
sys.exit(1 if fails else 0)
