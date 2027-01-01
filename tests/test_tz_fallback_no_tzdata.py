"""card_history and agents_view import and format times with no
tzdata (fixed CST fallback) (#4672)."""
import sys, zoneinfo
sys.path.insert(0, "modules/comms-app")


def boom(key):
    raise zoneinfo.ZoneInfoNotFoundError(key)


zoneinfo.ZoneInfo = boom
import card_history, agents_view

got = card_history.when("2026-12-30T12:00:00Z")
assert got == "2026-12-30 06:00 CST", got
assert agents_view.TZ.tzname(None) == "CST"
print("ok")
