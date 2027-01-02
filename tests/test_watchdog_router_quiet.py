"""#4989: the watchdog raises ROUTER QUIET from the same reader and
threshold as the app's "router quiet since HH:MM" (hermetic)."""
import importlib.machinery, importlib.util, json, os, shutil, sys
import tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CHK = os.path.join(ROOT, "modules/claude/office-watchdog/check-office.py")
APP = os.path.join(ROOT, "modules/comms-app/serve-comms-app.py")
T = tempfile.mkdtemp()
os.environ.update(STATE_DIR=T, HOME=T, TZ="America/Chicago")
time.tzset()


def load(name, path):
    ld = importlib.machinery.SourceFileLoader(name, path)
    spec = importlib.util.spec_from_loader(name, ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


chk = load("check_office", CHK)
app = load("serve_comms_app", APP)
# 2027-01-01 16:46 CST: last workers row before the gap the user saw
T46 = int(time.mktime((2027, 1, 1, 16, 46, 0, 0, 0, -1)))


def write(rows, last=None):
    with open(os.path.join(T, "router-history.jsonl"), "w") as f:
        for r in rows:
            f.write(json.dumps(r) + "\n")
    p = os.path.join(T, "router-last.txt")
    if last is None:
        if os.path.exists(p):
            os.remove(p)
    else:
        open(p, "w").write(last)


def replay():
    """16:43-16:46 rows every minute, then one non-workers row."""
    rows = [{"time": T46 - 60 * i, "workers": {"claude2": {"state": "no-cards"},
                                               "claude3": {"state": "running"}}}
            for i in (3, 2, 1, 0)]
    rows.append({"time": T46 + 300, "kind": "admission-shadow"})
    return rows


class RouterQuiet(unittest.TestCase):
    def test_fresh_row_no_alarm(self):
        write(replay())
        self.assertEqual(chk.router_checks(T46 + 540), {})

    def test_replay_alarm_by_1658(self):
        write(replay())
        self.assertEqual(chk.router_checks(T46 + 600), {})  # 16:56, not > 10 min
        p = chk.router_checks(T46 + 12 * 60)  # 16:58
        self.assertEqual(list(p), ["router:ROUTER QUIET"])
        self.assertIn("router quiet since 16:46", p["router:ROUTER QUIET"])

    def test_same_reason_as_app(self):
        write(replay())
        now = T46 + 16 * 60
        why = app.idle_reasons(now)
        self.assertEqual(set(why.values()), {"router quiet since 16:46"})
        msg = chk.router_checks(now)["router:ROUTER QUIET"]
        self.assertIn("app says " + why["claude2"], msg)

    def test_key_stable_and_cause_quoted(self):
        write(replay(), "2027-01-01 16:46:02 gh limit until 17:05\n")
        a = chk.router_checks(T46 + 12 * 60)
        b = chk.router_checks(T46 + 30 * 60)
        self.assertEqual(list(a), list(b))  # one alarm per gap (lesson 1179)
        self.assertIn("router-last.txt: 2027-01-01 16:46:02 gh limit until 17:05",
                      a["router:ROUTER QUIET"])

    def test_wired_into_tick(self):
        import inspect
        self.assertIn("**router_checks(now)", inspect.getsource(chk.run))

    def test_no_file_no_alarm(self):
        os.remove(os.path.join(T, "router-history.jsonl")) if os.path.exists(
            os.path.join(T, "router-history.jsonl")) else None
        self.assertEqual(chk.router_checks(T46), {})


if __name__ == "__main__":
    try:
        unittest.main()
    finally:
        shutil.rmtree(T, True)
