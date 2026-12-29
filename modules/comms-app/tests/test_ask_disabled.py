#!/usr/bin/env python3
"""test_ask_disabled.py: the Ask button looks disabled while a send runs (#1151).

No node here, so CSS and JS are checked as text; the browser check is the
6d-chat-sending step in take-screenshots.py.
Run: python3 -I test_ask_disabled.py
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


check("CSS dims a disabled Ask button and shows not-allowed",
      re.search(r'#qsend:disabled[^{]*\{opacity:\.\d+;cursor:not-allowed\}', src) is not None)
check("qbusy sets disabled and aria-disabled together",
      'function qbusy(b){$("cstop").hidden=!b;var e=$("qsend");e.disabled=b;'
      'e.setAttribute("aria-disabled",b?"true":"false")}' in src)
check("ask() never sets qsend.disabled directly (all go through qbusy)",
      '$("qsend").disabled=' not in src)
check("qbusy(true) twice, qbusy(false) four times (ask and ctxsend: send, ok/error, network error)",
      src.count("qbusy(true);") == 2 and src.count("qbusy(false);") == 4)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
