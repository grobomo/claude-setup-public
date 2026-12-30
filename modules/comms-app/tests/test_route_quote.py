#!/usr/bin/env python3
"""test_route_quote.py (#4217): quote checker. PASS/FAIL lines, exit 1 on failure."""
import os, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import route_quote as r

bad = 0


def t(name, ok):
    global bad
    print(("PASS " if ok else "FAIL ") + name)
    bad += not ok


turns = ["fix the  stop button", "Always use my exact words"]
t("substring passes", r.check_quote("stop button", turns))
t("whitespace normalised", r.check_quote("fix the stop button", turns))
t("invented fails", not r.check_quote("repair the halt control", turns))
t("empty fails", not r.check_quote("  ", turns))
newest = "please add dark mode"
good = 'ROUTE: new: "add dark mode"'
t("answer used", r.choose_request(good, "", newest) == "add dark mode")
bad_a = 'ROUTE: new: "implement a night theme"'
t("retry used", r.choose_request(bad_a, good, newest) == "add dark mode")
t("newest verbatim", r.choose_request(bad_a, bad_a, newest) == newest)
t("no route line -> newest", r.choose_request("hello", None, newest) == newest)
two = 'ROUTE: new: "add dark mode"\nROUTE: new: "please"'
t("two asks, two requests", r.choose_requests(two, "", newest) == ["add dark mode", "please"])
mixed = good + "\n" + bad_a
t("one invented ask refuses the answer", r.choose_requests(mixed, "", newest) == [newest])
bare = 'ROUTE: new\nsecond line'
t("bare ROUTE line takes no next line", r.split_asks(bare) == [])
t("bare ROUTE line -> newest", r.choose_requests(bare, "", newest) == [newest])
sys.exit(1 if bad else 0)
