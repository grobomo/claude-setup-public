"""Fence tests (#2069): a write is refused unless the role is primary; the check is in the write's transaction."""
import os, shutil, sqlite3, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "hub"))
import store as S  # noqa: E402


class Clock:
    def now(self):
        return 1000


def noop(c):
    return "ok", {}


class T(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="hub-fence-")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.path = os.path.join(self.dir, "t.db")
        self.st = S.Store(self.path, Clock())
        self.addCleanup(self.st.close)

    def set_fence(self, role, epoch=None):
        c = sqlite3.connect(self.path, isolation_level=None)
        c.execute("UPDATE fence SET role=?, epoch=COALESCE(?, epoch)", (role, epoch))
        c.close()

    def count(self):
        return self.st.read("SELECT COUNT(*) n FROM event")[0]["n"]

    def test_seed_row_is_primary_epoch_0(self):
        self.assertEqual(self.st.read("SELECT epoch, role FROM fence"), [{"epoch": 0, "role": "primary"}])

    def test_primary_writes_and_stamps_epoch(self):
        self.set_fence("primary", 3)
        _, eid = self.st.write("x.y", "a", noop)
        self.assertEqual(self.st.read("SELECT epoch FROM event WHERE id=?", (eid,)), [{"epoch": 3}])

    def test_standby_and_fenced_refuse_and_add_nothing(self):
        for role in ("standby", "fenced"):
            self.set_fence(role)
            before, ran = self.count(), []
            with self.assertRaises(S.FencedError):
                self.st.write("x.y", "a", lambda c: (ran.append(1), ("r", {}))[1])
            self.assertEqual(self.count(), before)
            self.assertEqual(ran, [], "write function must not run when refused")

    def test_refused_write_leaves_no_partial_change(self):
        self.set_fence("fenced")
        with self.assertRaises(S.FencedError):
            self.st.write("x.y", "a", noop)
        self.set_fence("primary")
        self.st.write("x.y", "a", noop)  # the lock and connection are usable again
        self.assertEqual(self.count(), 1)

    def test_check_shares_the_write_transaction(self):
        # Another connection cannot change the role between the check and the commit:
        # the write holds the write lock (BEGIN IMMEDIATE) from before the check.
        other = sqlite3.connect(self.path, isolation_level=None, timeout=0.2)
        self.addCleanup(other.close)
        seen = {}

        def fn(c):
            seen["in_tx"] = c.in_transaction
            try:
                other.execute("UPDATE fence SET role='fenced'")
                seen["blocked"] = False
            except sqlite3.OperationalError:
                seen["blocked"] = True
            return "r", {}

        self.st.write("x.y", "a", fn)
        self.assertTrue(seen["in_tx"])
        self.assertTrue(seen["blocked"])
        self.assertEqual(self.st.read("SELECT role FROM fence")[0]["role"], "primary")

    def test_migration_twice_and_bad_role(self):
        self.assertEqual(S.migrate(self.st.w), [])
        self.assertEqual(self.st.read("SELECT COUNT(*) n FROM fence")[0]["n"], 1)
        with self.assertRaises(sqlite3.IntegrityError):
            self.st.w.execute("UPDATE fence SET role='boss'")
        with self.assertRaises(sqlite3.IntegrityError):
            self.st.w.execute("INSERT INTO fence(id, epoch, role) VALUES (2, 0, 'primary')")


if __name__ == "__main__":
    unittest.main()
