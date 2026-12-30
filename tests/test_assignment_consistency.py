import json, os, sqlite3, subprocess, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "tools", "check-assignment-consistency")


class T(unittest.TestCase):
    def td(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        return t.name

    def run_check(self, cards, rows):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        db = os.path.join(d.name, "routes.db")
        c = sqlite3.connect(db)
        c.execute("CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER,"
                  " pid INTEGER, state TEXT, pr TEXT, st INTEGER DEFAULT 0)")
        now = int(time.time())
        for n, w, age, st in rows:
            c.execute("INSERT INTO routes(card,worker,started,pid,state) VALUES(?,?,?,0,?)",
                      (n, w, now - age, st))
        c.commit(); c.close()
        cf = os.path.join(d.name, "cards.json")
        with open(cf, "w") as f:
            json.dump(cards, f)
        env = dict(os.environ, ROUTE_DB=db, STATE_DIR=d.name)
        r = subprocess.run([TOOL, "--cards", cf], env=env, capture_output=True, text=True)
        with open(os.path.join(d.name, "assignment-mismatch.count")) as f:
            cnt = f.read()
        return r, cnt, db, env, cf

    def test_ok(self):
        r, cnt, *_ = self.run_check([{"number": 5, "status": "Now", "agent": "w1"}],
                                    [(5, "w1", 5000, "running")])
        self.assertEqual(r.stdout.strip(), "assignment-check: ok")
        self.assertIn("ticks=1 bad=0", cnt)

    def test_each_kind(self):
        cards = [{"number": 1, "status": "Now", "agent": "w1"},
                 {"number": 2, "status": "Now", "agent": "w1"},
                 {"number": 3, "status": "Now", "labels": ["manager"]},
                 {"number": 4, "status": "Queued"},
                 {"number": 6, "status": "Queued"}]
        rows = [(2, "w2", 5000, "running"), (4, "w3", 5000, "running"),
                (6, "w4", 30, "running"), (7, "w5", 5000, "review")]
        r, cnt, *_ = self.run_check(cards, rows)
        self.assertEqual(r.stdout.strip(),
                         "assignment-check: 3 mismatch: #1:now-no-route "
                         "#2:agent-differs #4:route-not-now")
        self.assertIn("ticks=1 bad=1", cnt)

    def test_normal_states_not_faults(self):
        # PR waiting (review row) and manager card: zero mismatches
        cards = [{"number": 1, "status": "Now"},
                 {"number": 2, "status": "Now", "labels": ["manager"]}]
        r, *_ = self.run_check(cards, [(1, "w1", 5000, "review")])
        self.assertEqual(r.stdout.strip(), "assignment-check: ok")

    def test_pin_is_normal_and_fault_counts_one(self):
        cards = [{"number": 1, "status": "Now"}, {"number": 9, "status": "Now"}]
        r, cnt, db, env, cf = self.run_check(cards, [])
        self.assertIn("2 mismatch", r.stdout)
        os.makedirs(os.path.join(env["STATE_DIR"], "PIN"))
        with open(os.path.join(env["STATE_DIR"], "PIN", "w1"), "w") as f:
            f.write("1\n")
        r = subprocess.run([TOOL, "--cards", cf], env=env, capture_output=True, text=True)
        self.assertEqual(r.stdout.strip(), "assignment-check: 1 mismatch: #9:now-no-route")

    def test_counter_accumulates_and_report_only(self):
        r, cnt, db, env, cf = self.run_check([{"number": 1, "status": "Now"}], [])
        before = os.stat(db).st_mtime_ns
        subprocess.run([TOOL, "--cards", cf], env=env, capture_output=True)
        with open(os.path.join(env["STATE_DIR"], "assignment-mismatch.count")) as f:
            c2 = f.read()
        self.assertIn("ticks=2 bad=2", c2)
        self.assertEqual(os.stat(db).st_mtime_ns, before)

    def test_missing_db_is_exit_2(self):
        d = self.td(); cf = os.path.join(d, "c.json"); open(cf, "w").close()
        with open(cf, "w") as f:
            f.write("[]")
        r = subprocess.run([TOOL, "--cards", cf], env=dict(os.environ, ROUTE_DB=d + "/no", STATE_DIR=d),
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 2)


if __name__ == "__main__":
    unittest.main()
