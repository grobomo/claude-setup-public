"""Hub store (#1761): SQLite in WAL mode, migrations, and the event log.

Rule 1 (wiki/plans/rebuild-phase-1.md): every write appends exactly one event in
the same transaction. The only way to change data is Store.write(); it opens the
transaction, runs your function, appends the event and commits. If the function
adds no event or its own, the transaction is rolled back and StoreError raised.
Rule 5: time comes from the clock object you pass in. Stdlib only.
"""
import glob, json, os, re, sqlite3, threading

HERE = os.path.dirname(os.path.abspath(__file__))
MIGRATIONS = os.path.join(HERE, "migrations")


class StoreError(Exception):
    pass


class FencedError(StoreError):
    """The hub's role is not primary (#2069): no write is taken."""


def migration_files(directory=MIGRATIONS):
    files = sorted(glob.glob(os.path.join(directory, "[0-9][0-9][0-9]-*.sql")))
    nums = [int(os.path.basename(f)[:3]) for f in files]
    if nums != list(range(1, len(nums) + 1)):
        raise StoreError("migration numbers must be 001, 002, ... without gaps: %s" % nums)
    return list(zip(nums, files))


def statements(sql):
    """Split a script into statements; sqlite3.complete_statement knows quotes and comments."""
    buf = ""
    for line in sql.splitlines(True):
        buf += line
        if sqlite3.complete_statement(buf):
            yield buf
            buf = ""
    if buf.strip() and not all(l.strip().startswith("--") or not l.strip() for l in buf.splitlines()):
        raise StoreError("migration ends in an unfinished statement")


def migrate(conn, directory=MIGRATIONS):
    """Apply missing migrations, each in one transaction. Safe to run twice. Returns versions applied."""
    conn.execute("CREATE TABLE IF NOT EXISTS schema_version (version INTEGER PRIMARY KEY)")
    applied = []
    for num, path in migration_files(directory):
        conn.execute("BEGIN IMMEDIATE")
        try:
            if conn.execute("SELECT 1 FROM schema_version WHERE version=?", (num,)).fetchone():
                conn.execute("ROLLBACK")
                continue
            with open(path) as f:
                for st in statements(f.read()):
                    conn.execute(st)
            conn.execute("INSERT INTO schema_version(version) VALUES (?)", (num,))
            conn.execute("COMMIT")
            applied.append(num)
        except BaseException:
            conn.execute("ROLLBACK")
            raise
    return applied


def connect(path, readonly=False):
    conn = sqlite3.connect(path, isolation_level=None, check_same_thread=False, timeout=5)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA busy_timeout=5000")
    conn.execute("PRAGMA foreign_keys=ON")
    if not readonly:
        conn.execute("PRAGMA journal_mode=WAL")
        conn.execute("PRAGMA synchronous=FULL")
    return conn


class Store:
    """One writer connection behind a lock; readers get their own connection per thread."""

    def __init__(self, path, clock, migrations=MIGRATIONS):
        self.path, self.clock = path, clock
        self.lock = threading.RLock()
        self.local = threading.local()
        self.w = connect(path)
        migrate(self.w, migrations)

    def reader(self):
        c = getattr(self.local, "conn", None)
        if c is None:
            c = self.local.conn = connect(self.path, readonly=True)
        return c

    def read(self, sql, args=()):
        return [dict(r) for r in self.reader().execute(sql, args).fetchall()]

    def next_id(self, conn, prefix):
        """Ids like t-1, l-2 (same shape as the stub). Call inside write()."""
        conn.execute("INSERT INTO counter(prefix, n) VALUES (?, 1) "
                     "ON CONFLICT(prefix) DO UPDATE SET n = n + 1", (prefix,))
        return "%s-%d" % (prefix, conn.execute("SELECT n FROM counter WHERE prefix=?", (prefix,)).fetchone()[0])

    def write(self, etype, agent, fn, fence_route=False):
        """Rule 1. fn(conn) does the changes and returns (result, event_data).
        Returns (result, event_id). All of it commits together or not at all."""
        with self.lock:
            c = self.w
            c.execute("BEGIN IMMEDIATE")
            try:
                # Fence (#2069): read inside this transaction, so no role change can slip in before COMMIT.
                epoch, role = c.execute("SELECT epoch, role FROM fence WHERE id=1").fetchone()
                if role != "primary" and not fence_route:  # /fence/* may change a fenced hub (#2134)
                    raise FencedError("stale_epoch: hub role is %s (epoch %d), writes refused" % (role, epoch))
                before = c.execute("SELECT COUNT(*) FROM event").fetchone()[0]
                result, data = fn(c)
                if isinstance(data, dict) and "_etype" in data:  # fn picks the event type
                    data = dict(data)
                    etype = data.pop("_etype")
                if c.execute("SELECT COUNT(*) FROM event").fetchone()[0] != before:
                    raise StoreError("write function must not append events itself")
                cur = c.execute("INSERT INTO event(type, at, agent, data, epoch) VALUES (?,?,?,?,?)",
                                (etype, self.clock.now(), agent, json.dumps(data or {}), epoch))
                c.execute("COMMIT")
                return result, cur.lastrowid
            except BaseException:
                c.execute("ROLLBACK")
                raise

    def events_after(self, after=0, limit=None):
        """Events with id > after, oldest first; at most `limit` (None: all)."""
        sql = "SELECT id, type, at, agent, data, epoch FROM event WHERE id > ? ORDER BY id"
        args = (after,)
        if limit is not None:
            sql, args = sql + " LIMIT ?", (after, limit)
        rows = self.read(sql, args)
        for r in rows:
            r["data"] = json.loads(r["data"])
        return rows

    def last_event_id(self):
        """Newest event id, 0 on an empty hub (#2352)."""
        return self.read("SELECT COALESCE(MAX(id), 0) AS n FROM event")[0]["n"]

    def fence(self):
        """(epoch, role, since) of the one fence row (#2134). Read on the writer: callers hold the lock."""
        return tuple(self.w.execute("SELECT epoch, role, since FROM fence WHERE id=1").fetchone())

    def integrity_ok(self):
        return self.w.execute("PRAGMA integrity_check").fetchone()[0] == "ok"

    def close(self):
        self.w.close()
