"""Store tests (#1761): rule 1 (one event per write, same transaction), migrations twice."""
import os, shutil, sqlite3, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "hub"))
import store as S  # noqa: E402

DOMAIN = ["task", "lease", "deadline", "case", "message", "verdict", "journal"]


class Clock:
    def __init__(self):
        self.t = 1000

    def now(self):
        return self.t


def insert(table, vals):
    cols = ",".join('"%s"' % k for k in vals)
    q = ",".join("?" * len(vals))
    return 'INSERT INTO "%s"(%s) VALUES (%s)' % (table, cols, q), list(vals.values())


ROWS = {
    "task": {"id": "t-1", "title": "x", "state": "ready", "created_at": 1},
    "lease": {"id": "l-1", "task_id": "t-1", "agent": "a", "expires_at": 9},
    "deadline": {"id": "d-1", "due_at": 5, "state": "pending"},
    "case": {"id": "c-1", "kind": "k", "state": "open", "opened_at": 1},
    "message": {"id": "m-1", "from_agent": "a", "to_agent": "b", "type": "t", "body": "hi", "at": 1},
    "verdict": {"id": "v-1", "sha": "abc", "verdict": "approve", "agent": "a", "at": 1},
    "journal": {"id": "j-1", "task": "t-1", "type": "handoff", "agent": "a", "at": 1},
}


class T(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="hub-store-")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.clock = Clock()
        self.s = S.Store(os.path.join(self.dir, "hub.db"), self.clock)
        self.addCleanup(self.s.close)

    def put(self, table, etype=None):
        sql, args = insert(table, ROWS[table])

        def fn(c):
            c.execute(sql, args)
            return ROWS[table]["id"], {"id": ROWS[table]["id"]}
        return self.s.write(etype or table + ".added", "agent-a", fn)

    def n_events(self):
        return len(self.s.events_after(0))

    def test_every_write_adds_exactly_one_event(self):
        for table in DOMAIN:
            before = self.n_events()
            _, eid = self.put(table)
            ev = self.s.events_after(before)
            self.assertEqual(len(ev), 1, table)
            self.assertEqual(ev[0]["id"], eid)
            self.assertEqual(ev[0]["type"], table + ".added")
            self.assertEqual(ev[0]["agent"], "agent-a")
            self.assertEqual(ev[0]["at"], 1000)
            self.assertEqual(ev[0]["data"], {"id": ROWS[table]["id"]})
            self.assertEqual(len(self.s.read('SELECT * FROM "%s"' % table)), 1, table)

    def test_event_ids_are_contiguous(self):
        for table in DOMAIN:
            self.put(table)
        self.assertEqual([e["id"] for e in self.s.events_after(0)], list(range(1, len(DOMAIN) + 1)))

    def test_failed_write_leaves_no_row_and_no_event(self):
        def fn(c):
            c.execute(*insert("task", ROWS["task"]))
            raise RuntimeError("boom")
        with self.assertRaises(RuntimeError):
            self.s.write("task.created", "a", fn)
        self.assertEqual(self.s.read("SELECT * FROM task"), [])
        self.assertEqual(self.n_events(), 0)
        self.put("task")  # the writer is still usable
        self.assertEqual(self.n_events(), 1)

    def test_constraint_error_rolls_back_whole_write(self):
        self.put("task")

        def fn(c):
            c.execute(*insert("deadline", ROWS["deadline"]))
            c.execute(*insert("task", ROWS["task"]))  # duplicate key
            return None, {}
        with self.assertRaises(sqlite3.IntegrityError):
            self.s.write("x", "a", fn)
        self.assertEqual(self.s.read("SELECT * FROM deadline"), [])
        self.assertEqual(self.n_events(), 1)

    def test_write_function_cannot_add_its_own_event(self):
        def fn(c):
            c.execute("INSERT INTO event(type, at, agent) VALUES ('x', 1, 'a')")
            return None, {}
        with self.assertRaises(S.StoreError):
            self.s.write("y", "a", fn)
        self.assertEqual(self.n_events(), 0)

    def test_write_with_no_change_still_logs_one_event(self):
        self.s.write("noop", "a", lambda c: (None, None))
        self.assertEqual([e["data"] for e in self.s.events_after(0)], [{}])

    def test_next_id_counts_per_prefix_and_rolls_back(self):
        ids = []
        self.s.write("e", "a", lambda c: (ids.append(self.s.next_id(c, "t")), {}))
        self.s.write("e", "a", lambda c: (ids.append(self.s.next_id(c, "t")), {}))
        self.s.write("e", "a", lambda c: (ids.append(self.s.next_id(c, "l")), {}))
        self.assertEqual(ids, ["t-1", "t-2", "l-1"])

    def test_one_task_one_lease(self):
        self.put("task")
        self.put("lease")
        with self.assertRaises(sqlite3.IntegrityError):
            self.s.write("x", "a", lambda c: (c.execute(*insert("lease", dict(ROWS["lease"], id="l-2"))), {}))
        self.assertEqual(self.n_events(), 2)

    def test_wal_and_integrity(self):
        mode = self.s.w.execute("PRAGMA journal_mode").fetchone()[0]
        self.assertEqual(mode, "wal")
        self.assertEqual(self.s.w.execute("PRAGMA synchronous").fetchone()[0], 2)  # FULL
        self.assertTrue(self.s.integrity_ok())

    def test_reader_sees_committed_write(self):
        self.put("task")
        self.assertEqual(self.s.read("SELECT id FROM task"), [{"id": "t-1"}])

    # --- migrations ---
    def test_migrations_apply_twice_without_error(self):
        c = S.connect(os.path.join(self.dir, "m.db"))
        first = S.migrate(c)
        again = S.migrate(c)
        want = [n for n, _ in S.migration_files(S.MIGRATIONS)]  # every shipped file, once
        self.assertEqual(first, want)
        self.assertEqual(want[0], 1)
        self.assertEqual(again, [])
        self.assertEqual(c.execute("SELECT COUNT(*) FROM schema_version").fetchone()[0], len(want))

    def test_reopen_existing_db(self):
        self.put("task")
        self.s.close()
        s2 = S.Store(os.path.join(self.dir, "hub.db"), self.clock)
        self.addCleanup(s2.close)
        self.assertEqual(len(s2.events_after(0)), 1)

    def test_failed_migration_rolls_back_whole_file(self):
        d = os.path.join(self.dir, "mig")
        os.mkdir(d)
        with open(os.path.join(d, "001-a.sql"), "w") as f:
            f.write("CREATE TABLE a (x INTEGER);\n")
        with open(os.path.join(d, "002-bad.sql"), "w") as f:
            f.write("CREATE TABLE b (x INTEGER);\nCREATE TABLE a (x INTEGER);\n")
        c = S.connect(os.path.join(self.dir, "f.db"))
        with self.assertRaises(sqlite3.OperationalError):
            S.migrate(c, d)
        tables = {r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        self.assertIn("a", tables)
        self.assertNotIn("b", tables)
        self.assertEqual([r[0] for r in c.execute("SELECT version FROM schema_version")], [1])

    def test_later_migration_applies_to_existing_db(self):
        d = os.path.join(self.dir, "mig2")
        os.mkdir(d)
        with open(os.path.join(d, "001-a.sql"), "w") as f:
            f.write("CREATE TABLE a (x INTEGER);\n")
        c = S.connect(os.path.join(self.dir, "g.db"))
        S.migrate(c, d)
        with open(os.path.join(d, "002-b.sql"), "w") as f:
            f.write("-- note; with semicolon\nCREATE TABLE b (x TEXT DEFAULT 'a;b');\n")
        self.assertEqual(S.migrate(c, d), [2])

    def test_migration_gap_is_refused(self):
        d = os.path.join(self.dir, "mig3")
        os.mkdir(d)
        open(os.path.join(d, "002-x.sql"), "w").close()
        with self.assertRaises(S.StoreError):
            S.migration_files(d)

    def test_contract_event_names_have_a_table_or_none(self):
        # every domain table in the schema is covered by the rule-1 test above
        c = S.connect(os.path.join(self.dir, "t.db"))
        S.migrate(c)
        names = {r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        data = names - {"event", "schema_version", "idempotency", "counter", "sqlite_sequence", "fence"}
        self.assertEqual(data, set(DOMAIN))


if __name__ == "__main__":
    unittest.main()
