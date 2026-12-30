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


def hist(name, user, per_day, days=14, rules=None):
    """per_day: int or function(age) -> blocks; rules: function(age)->dict."""
    p = os.path.join(T, name)
    with open(p, "w") as f:
        for age in range(days):
            n = per_day(age) if callable(per_day) else per_day
            r = rules(age) if rules else ({"P0 #1": n} if n else {})
            f.write(json.dumps({"day": (TODAY - datetime.timedelta(age)).isoformat(),
                                "user": user, "blocks": n, "errors": n,
                                "streaks": 0,
                                "kinds": {"hook": n, "gate": 0, "harness": 0},
                                "rules": r}) + "\n")
    return p


def its(*paths):
    return ft.items(list(paths), TODAY)


check("a 14 flat days: no item", its(hist("a", "w1", 4)) == [])
rise = hist("b", "w2", lambda age: 10 if age < 7 else 4,
            rules=lambda age: ({"P0 #11": 6, "P1 #22": 3, "#33": 1} if age < 7
                               else {"P0 #11": 4}))
r = its(rise)
check("b rise 4/day -> 10/day: one item", len(r) == 1 and "w2" in r[0][1])
check("b item names top reasons, biggest rise first",
      r and r[0][2].index("hook blocks") < r[0][2].index("P1 #22")
      < r[0][2].index("P0 #11") and "#33" not in r[0][2])  # only the top 3
check("c 10 days of rising history: no item",
      its(hist("c", "w3", lambda age: 10 if age < 5 else 0, days=10)) == [])
def weekly(name, user, last, prev):
    """Totals only: LAST blocks on age 0, PREV on age 8, 14 days of lines."""
    def n(age):
        return last if age == 0 else prev if age == 8 else 0
    return hist(name, user, n, rules=lambda age:
                {"P0 #1": n(age)} if n(age) else {})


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
                     "\"streaks\":2,\"kinds\":{\"hook\":5,\"gate\":1,\"harness\":1},"
                     "\"reasons\":[[5,\"PreToolUse:Bash hook error: P0 #1728: commit and\"],"
                     "[1,\"Exit code 1 SECRET tool output refused by x\"]]}'\n")
os.chmod(cnt, 0o755)
os.environ["FRICTION_COUNTER"] = cnt
h = os.path.join(T, "fr", "history.jsonl")
rc = [ft.main(["record", "--history", h, "--user", "u1", "--day", "2026-12-28"])
      for _ in range(2)]
lines = open(h).read().splitlines()
check("g record twice the same day: one line, numbers right",
      rc == [0, 0] and len(lines) == 1 and json.loads(lines[0])["blocks"] == 7)
rec = json.loads(lines[0])
check("g2 line has kind counts and the rule id, no transcript text",
      rec["kinds"] == {"hook": 5, "gate": 1, "harness": 1}
      and rec["rules"] == {"P0 #1728": 5} and "reasons" not in rec
      and "SECRET" not in lines[0] and "commit" not in lines[0])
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
# local users: default paths = own + other users' files, wired into check/text
fh = os.path.join(T, "homes")
for u, n in (("claude5", 4), ("claude6", 4)):
    p = os.path.join(fh, u, ft.HISTORY_REL)
    os.makedirs(os.path.dirname(p))
    os.rename(hist("x" + u, u, lambda age, n=n: 12 if age < 7 else n), p)
os.makedirs(os.path.join(fh, "claude7", os.path.dirname(ft.HISTORY_REL)))
os.environ["FRICTION_HOME_GLOB"] = fh + "/claude*"
os.environ.pop("FRICTION_HISTORIES", None)
dp = ft.default_paths()
check("j default paths: own file first, then each readable other user",
      dp[0] == ft.HISTORY and [x.split("/.local")[0].rsplit("/", 1)[1] for x in dp[1:]]
      == ["claude5", "claude6"])
import io, contextlib


def run(*a):
    b = io.StringIO()
    with contextlib.redirect_stdout(b):
        ft.main(list(a))
    return b.getvalue()


ft.HISTORY = os.path.join(T, "none.jsonl")  # own file absent here
o = run("text", "--today", "2026-12-28")
check("j text lists both local users with no argument",
      "claude5: last 7 days 84 blocks" in o and "claude6:" in o and "RISING" in o)
o = run("check", "--today", "2026-12-28", "--state", os.path.join(T, "st2.json"))
check("j check with no argument flags both local users",
      "rising for claude5" in o and "rising for claude6" in o)
check("j item shows kind labels, not text", "hook blocks: +" in o)
raise SystemExit(1 if fails else 0)
