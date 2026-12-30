#!/usr/bin/python3 -I
"""#2230: friction trend. Fixture history files, fake counter and secretary."""
import atexit, shutil, datetime, importlib.util, json, os, stat, tempfile

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
fails = 0


def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond


spec = importlib.util.spec_from_file_location(
    "ft", os.environ.get("FT_PATH") or os.path.join(D, "friction_trend.py"))
ft = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ft)
TODAY = datetime.date(2026, 12, 28)


def hist(name, user, per_day, days=14, reasons=None):
    """per_day: int or function(age) -> blocks; reasons: function(age)->list."""
    p = os.path.join(T, name)
    with open(p, "w") as f:
        for age in range(days):
            n = per_day(age) if callable(per_day) else per_day
            r = reasons(age) if reasons else ([[n, "hook error: X"]] if n else [])
            f.write(json.dumps({"day": (TODAY - datetime.timedelta(age)).isoformat(),
                                "user": user, "blocks": n, "errors": n,
                                "streaks": 0, "reasons": r}) + "\n")
    return p


def its(*paths):
    return ft.items(list(paths), TODAY)


check("a 14 flat days: no item", its(hist("a", "w1", 4)) == [])
rise = hist("b", "w2", lambda age: 10 if age < 7 else 4,
            reasons=lambda age: ([[6, "hook error: A"], [3, "refused by B"],
                                  [1, "Blocked: C"]] if age < 7
                                 else [[4, "hook error: A"]]))
r = its(rise)
check("b rise 4/day -> 10/day: one item", len(r) == 1 and "w2" in r[0][1])
check("b item names top reasons, biggest rise first",
      r and r[0][2].index("refused by B") < r[0][2].index("hook error: A")
      and "Blocked: C" in r[0][2])
check("c 10 days of rising history: no item",
      its(hist("c", "w3", lambda age: 10 if age < 5 else 0, days=10)) == [])
def weekly(name, user, last, prev):
    """Totals only: LAST blocks on age 0, PREV on age 8, 14 days of lines."""
    def n(age):
        return last if age == 0 else prev if age == 8 else 0
    return hist(name, user, n, reasons=lambda age:
                [[n(age), "hook error: X"]] if n(age) else [])


check("d 1 -> 2 counts (+100%, 1 more): no item", its(weekly("d", "w4", 2, 1)) == [])
check("e 2 -> 6 counts (+200%, 4 more): no item", its(weekly("e", "w5", 6, 2)) == [])
check("e2 0 -> 5 counts (5 more): one item", len(its(weekly("e2", "w8", 5, 0))) == 1)
check("e3 10 -> 14 counts (5 more is not enough, +40%): no item",
      its(weekly("e3", "w9", 14, 10)) == [])
flat_users = its(hist("f", "w7", 4), rise)
check("f one item per rising user only", len(flat_users) == 1)

# record: fake counter, replace the day's line, mode 640
cnt = os.path.join(T, "counter")
open(cnt, "w").write("#!/bin/sh\necho '{\"session\":\"s1\",\"blocks\":1}'\n"
                     "echo '{\"session\":\"TOTAL\",\"blocks\":7,\"errors\":9,"
                     "\"streaks\":2,\"reasons\":[[7,\"hook error: X\"]]}'\n")
os.chmod(cnt, 0o755)
os.environ["FRICTION_COUNTER"] = cnt
h = os.path.join(T, "fr", "history.jsonl")
rc = [ft.main(["record", "--history", h, "--user", "u1", "--day", "2026-12-28"])
      for _ in range(2)]
lines = open(h).read().splitlines()
check("g record twice the same day: one line, numbers right",
      rc == [0, 0] and len(lines) == 1 and json.loads(lines[0])["blocks"] == 7)
check("g history mode 640, folder 750",
      stat.S_IMODE(os.stat(h).st_mode) == 0o640
      and stat.S_IMODE(os.stat(os.path.dirname(h)).st_mode) == 0o750)

# --post: one secretary item, not again within 7 days
sec = os.path.join(T, "sec")
log = os.path.join(T, "sec.log")
open(sec, "w").write('#!/bin/sh\necho "$@" >> %s\n' % log)
os.chmod(sec, 0o755)
os.environ["SECRETARY"] = sec
st = os.path.join(T, "state.json")
for day in ("2026-12-28", "2026-12-29", "2026-12-28"):
    ft.main(["check", "--today", day, "--state", st, "--post", rise])
n = open(log).read().count("add-local")
check("h --post files one item, not again within 7 days", n == 1)
check("h item is a secretary add-local alert",
      open(log).read().startswith("add-local alert friction rising for w2"))
check("i text names RISING; a short history says so",
      "RISING" in ft.text([rise], TODAY)
      and "under 14 days" in ft.text([hist("s", "w3", 5, days=5)], TODAY))
raise SystemExit(1 if fails else 0)
