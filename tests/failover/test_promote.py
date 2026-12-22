#!/usr/bin/env python3
"""Tests for modules/failover/promote and fence-self (#2045).

No sudo, no real ssh. Fakes: a multiplexer script (check, fence, epoch
authority, restore-hub, clock, ping), and a fake hub on a Unix socket in this
process. A fake can kill promote with SIGKILL at a named point (KILL_AT, once),
to prove a re-run reaches the same end state.
"""
import json, os, socketserver, sqlite3, struct, subprocess, sys, tempfile, threading, unittest
import http.server, socket, signal

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PROMOTE = os.path.join(ROOT, "modules", "failover", "promote")
FENCE_SELF = os.path.join(ROOT, "modules", "failover", "fence-self")

FAKE = r'''
import os, sys
d = os.environ["FAKE_DIR"]
name, args = sys.argv[1], sys.argv[2:]
def log(s):
    open(d + "/log", "a").write(s + "\n")
def maybe_kill(point):
    m = d + "/killed-" + point
    if os.environ.get("KILL_AT") == point and not os.path.exists(m):
        open(m, "w").close()
        os.kill(os.getppid(), 9)
        import time; time.sleep(5)
def flag(n):
    return os.path.exists(d + "/" + n)
log(name + " " + " ".join(args))
if name == "check":
    print("last ping 40 min ago, main host silent")
    maybe_kill("check"); sys.exit(1 if flag("check-fails") else 0)
if name == "fence":
    maybe_kill("fence"); sys.exit(1 if flag("ssh-down") else 0)
if name == "epoch":
    p = d + "/epoch"
    cur = open(p).read().strip() if os.path.exists(p) else ""
    if flag("epoch-lost") or not cur.isdigit():
        sys.exit(4)
    if args == ["get"]:
        print(cur); sys.exit(0)
    if args[0] == "bump" and args[1] == "--from":
        if args[2] != cur:
            sys.exit(4)
        open(p, "w").write(str(int(cur) + 1))
        print(int(cur) + 1)
        maybe_kill("epoch")
        sys.exit(0)
    sys.exit(1)
if name == "restore":
    if flag("no-backup"):
        print("no usable backup", file=sys.stderr); sys.exit(2)
    if flag("restore-broken"):
        sys.exit(3)
    open(d + "/hub-up", "w").close()
    print("restored event=7 age=60")
    maybe_kill("restore"); sys.exit(0)
if name == "clock":
    open(d + "/clock-on", "w").close()
    maybe_kill("clock"); sys.exit(0)
if name == "stopclock":
    if os.path.exists(d + "/clock-on"):
        os.unlink(d + "/clock-on")
    sys.exit(0)
if name == "ping":
    maybe_kill("announce"); sys.exit(1 if flag("ping-fails") else 0)
'''


class Hub(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True


def make_handler(t):
    class H(http.server.BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def do(self):
            n = int(self.headers.get("Content-Length") or 0)
            body = json.loads(self.rfile.read(n) or b"null")
            f = t.fence
            code, out = 200, None
            if self.command == "GET" and self.path == "/fence":
                out = dict(f)
            elif self.command == "GET" and self.path == "/health":
                out = {"ok": True, "contract_version": 6}
            elif self.command == "GET" and self.path.startswith("/events?after="):  # #2162
                after = int(self.path.split("=")[1])
                out = {"events": [{"id": i} for i in range(after + 1, t.hub_last + 1)]}
            elif self.path == "/fence/promote":
                if body["from_epoch"] != f["epoch"] or t.flagged("promote-refused"):
                    code, out = 409, {"error": "stale_epoch"}
                else:
                    f.update(epoch=body["to_epoch"], role="primary")
                    out = dict(f)
            elif self.path == "/fence/demote":
                f["role"] = body["to_role"]
                out = dict(f)
            elif self.path == "/journal":
                e = self.headers.get("X-Hub-Epoch")
                if t.flagged("no-fence-check") or (e is not None and int(e) >= f["epoch"] and f["role"] == "primary"):
                    code, out = 201, {"ok": True}
                else:
                    code, out = 409, {"error": "stale_epoch", "epoch": f["epoch"]}
            else:
                code, out = 404, {}
            odd = t.odd(self.command, self.path)
            if odd is not None:  # a misbehaving hub: raw bytes, then hang up
                self.wfile.write(odd)
                self.close_connection = True
                return
            raw = json.dumps(out).encode()
            self.send_response(code)
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)
            t.calls.append((self.command, self.path))
            if t.kill_on == (self.command, self.path) and not t.killed:
                t.killed = True
                pid = struct.unpack("3i", self.connection.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))[0]
                os.kill(pid, signal.SIGKILL)

        def handle_one_request(self):
            if not t.up():  # hub not started: drop the connection
                self.close_connection = True
                return
            super().handle_one_request()

        do_GET = do_POST = do
    return H


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.addCleanup(self.t.cleanup)
        r = self.d = self.t.name
        with open(r + "/fake.py", "w") as f:
            f.write(FAKE)
        self.pdir = r + "/promote"
        with open(r + "/epoch", "w") as f:
            f.write("4")
        with open(r + "/tokens.json", "w") as f:
            json.dump({"tok": "failover"}, f)
        self.fence = {"epoch": 4, "role": "standby", "since": 1, "lease_ok": True}
        self.odd_replies = {}
        self.hub_last, self.calls, self.kill_on, self.killed = 9, [], None, False
        sock = r + "/hub.sock"
        self.srv = Hub(sock, make_handler(self))
        threading.Thread(target=self.srv.serve_forever, daemon=True).start()
        self.addCleanup(self.srv.server_close)
        self.addCleanup(self.srv.shutdown)
        fk = lambda n: "%s -I %s/fake.py %s" % (sys.executable, r, n)
        e = {k: v for k, v in os.environ.items() if not k.startswith(("PROMOTE_", "EPOCH_", "RESTORE_", "KILL_"))}
        e.update(FAKE_DIR=r, PROMOTE_DIR=self.pdir, PROMOTE_HUB_SOCK=sock, PROMOTE_TOKENS=r + "/tokens.json",
                 PROMOTE_CHECK_CMD=fk("check"), PROMOTE_FENCE_CMD=fk("fence"), EPOCH_AUTHORITY=fk("epoch"),
                 RESTORE_HUB=fk("restore"), PROMOTE_START_CLOCK_CMD=fk("clock"),
                 PROMOTE_STOP_CLOCK_CMD=fk("stopclock"), PROMOTE_PING_CMD=fk("ping"))
        self.e = e

    def odd(self, cmd, path):
        """Raw reply for a request once the hub is primary, when a test asks."""
        if self.fence["role"] != "primary":
            return None
        return self.odd_replies.get((cmd, path))

    def up(self):
        return os.path.exists(self.d + "/hub-up")

    def flagged(self, n):
        return os.path.exists(self.d + "/" + n)

    def flag(self, n):
        open(self.d + "/" + n, "w").close()

    def go(self, *a, **env):
        return subprocess.run([sys.executable, "-I", PROMOTE] + list(a), env=dict(self.e, **env),
                              capture_output=True, text=True, timeout=120)

    def log(self):
        try:
            return open(self.d + "/log").read().splitlines()
        except OSError:
            return []

    def authority(self):
        with open(self.d + "/epoch") as f:
            return f.read().strip()

    def state(self):
        return json.load(open(self.pdir + "/promote.state"))

    # --- the gate ---
    def test_no_go_nothing_runs(self):
        for args in ([], ["--old-host-off", "me"], ["--abort"]):
            r = self.go(*args)
            self.assertEqual(r.returncode, 1, args)
        self.assertEqual(self.log(), [])
        self.assertFalse(os.path.exists(self.pdir))
        self.assertEqual(self.authority(), "4")

    def test_bad_usage(self):
        self.assertEqual(self.go("--go", "--nope").returncode, 1)
        self.assertEqual(self.go("--go", "--old-host-off").returncode, 1)
        self.assertEqual(self.log(), [])

    # --- hub misbehaves: exit 5, never a traceback (#2057) ---
    def no_traceback(self, r, word):
        self.assertEqual(r.returncode, 5, r.stderr)
        self.assertNotIn("Traceback", r.stderr)
        self.assertIn(word, r.stderr)

    def test_verify_fence_not_json_exits_5(self):
        body = b"not json"
        self.odd_replies[("GET", "/fence")] = b"HTTP/1.0 200 OK\r\nContent-Length: 8\r\n\r\n" + body
        self.no_traceback(self.go("--go"), "verify")

    def test_verify_bad_status_line_exits_5(self):
        self.odd_replies[("GET", "/fence")] = b"garbage\r\n\r\n"
        self.no_traceback(self.go("--go"), "verify")

    def test_verify_events_json_list_exits_5(self):
        self.odd_replies[("GET", "/events?after=6")] = b"HTTP/1.0 200 OK\r\nContent-Length: 2\r\n\r\n[]"
        self.no_traceback(self.go("--go"), "/events")

    def test_exit0_hub_exactly_at_backup(self):  # #2162: boundary, last == want passes
        self.hub_last = 7
        self.assertEqual(self.go("--go").returncode, 0)

    # --- exit codes ---
    def test_exit0_promoted(self):
        r = self.go("--go")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.authority(), "5")
        self.assertEqual((self.fence["epoch"], self.fence["role"]), (5, "primary"))
        self.assertTrue(self.flagged("clock-on"))
        self.assertEqual(self.state()["done"], ["check", "fence", "epoch", "restore", "hubfence", "clock", "verify", "announce"])
        self.assertIn("promotion to epoch 5", open(self.pdir + "/timeline.txt").read())
        order = [l.split()[0] for l in self.log()]
        self.assertEqual(order, ["check", "fence", "epoch", "epoch", "restore", "clock", "ping"])

    def test_exit2_no_backup(self):
        self.flag("no-backup")
        r = self.go("--go")
        self.assertEqual(r.returncode, 2, r.stderr)
        self.assertEqual(self.fence["role"], "standby")
        self.assertFalse(self.flagged("clock-on"))

    def test_exit3_old_host_not_confirmed(self):
        self.flag("ssh-down")
        r = self.go("--go")
        self.assertEqual(r.returncode, 3, r.stderr)
        self.assertEqual(self.authority(), "4")  # the epoch is not taken before the old host is off
        self.assertFalse([l for l in self.log() if l.startswith(("epoch", "restore"))])

    def test_console_confirmation_goes_on_and_is_recorded(self):
        self.flag("ssh-down")
        r = self.go("--go", "--old-host-off", "tester")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.state()["fenced_by"], "console:tester")

    def test_exit4_bump_refused(self):
        self.flag("epoch-lost")
        r = self.go("--go")
        self.assertEqual(r.returncode, 4, r.stderr)
        self.assertFalse([l for l in self.log() if l.startswith("restore")])

    def test_exit4_lost_race(self):
        # authority moves between get and bump: a fresh run must not adopt it
        s = self.e["EPOCH_AUTHORITY"]
        wrap = self.d + "/racy.sh"
        with open(wrap, "w") as f:
            f.write('#!/bin/sh\nif [ "$1" = bump ]; then echo 5 > %s/epoch; fi\nexec %s "$@"\n' % (self.d, s))
        os.chmod(wrap, 0o755)
        r = self.go("--go", EPOCH_AUTHORITY=wrap)
        self.assertEqual(r.returncode, 4, r.stderr)
        self.assertEqual(self.authority(), "5")

    def test_exit5_restore_broken(self):
        self.flag("restore-broken")
        self.assertEqual(self.go("--go").returncode, 5)

    def test_exit5_check_fails_old_epoch_write_accepted(self):
        self.flag("no-fence-check")
        r = self.go("--go")
        self.assertEqual(r.returncode, 5, r.stderr)
        self.assertIn("old epoch", r.stderr)

    def test_exit5_hub_behind_backup(self):
        self.hub_last = 6  # one below the backup's event 7 (#2162)
        r = self.go("--go")
        self.assertEqual(r.returncode, 5)
        self.assertIn("below the backup", r.stdout + r.stderr)

    def test_exit5_alert_not_real(self):
        self.flag("check-fails")
        r = self.go("--go")
        self.assertEqual(r.returncode, 5)
        self.assertFalse([l for l in self.log() if l.startswith(("fence", "epoch"))])

    def test_check_command_required(self):
        e = dict(self.e)
        del e["PROMOTE_CHECK_CMD"]
        r = subprocess.run([sys.executable, "-I", PROMOTE, "--go"], env=e, capture_output=True, text=True)
        self.assertEqual(r.returncode, 5)
        self.assertEqual(self.authority(), "4")

    def test_ping_failure_is_a_warning(self):
        self.flag("ping-fails")
        r = self.go("--go")
        self.assertEqual(r.returncode, 0)
        self.assertIn("warning", r.stdout)

    # --- kill and re-run ---
    def end_state(self):
        st = self.state()
        return (self.authority(), self.fence["epoch"], self.fence["role"], st["done"], st["epoch"],
                st["from"], self.flagged("clock-on"))

    def test_kill_at_every_step_then_rerun_same_end_state(self):
        self.assertEqual(self.go("--go").returncode, 0)
        want = self.end_state()
        points = ["check", "fence", "epoch", "restore", "clock", "announce"]
        for p in points:
            with self.subTest(kill=p):
                self.setUp()
                r = self.go("--go", KILL_AT=p)
                self.assertEqual(r.returncode, -9, (p, r.stdout, r.stderr))
                r = self.go("--go", KILL_AT=p)
                self.assertEqual(r.returncode, 0, (p, r.stdout, r.stderr))
                self.assertEqual(self.end_state(), want, p)
                self.assertEqual(self.authority(), "5")  # never bumped twice

    def test_kill_while_the_hub_is_promoted_then_rerun(self):
        for call in (("POST", "/fence/promote"), ("POST", "/journal")):
            with self.subTest(kill=call):
                self.setUp()
                self.kill_on = call
                r = self.go("--go")
                self.assertEqual(r.returncode, -9, (r.stdout, r.stderr))
                r = self.go("--go")
                self.assertEqual(r.returncode, 0, (r.stdout, r.stderr))
                self.assertEqual((self.authority(), self.fence["epoch"], self.fence["role"]), ("5", 5, "primary"))
                self.assertEqual(self.calls.count(("POST", "/fence/promote")), 1)

    def test_rerun_after_done_changes_nothing(self):
        self.assertEqual(self.go("--go").returncode, 0)
        n = len(self.log())
        self.assertEqual(self.go("--go").returncode, 0)
        self.assertEqual(self.log(), self.log()[:n])
        self.assertEqual(self.authority(), "5")

    def test_two_promotions_one_winner(self):
        a = subprocess.Popen([sys.executable, "-I", PROMOTE, "--go"], env=self.e, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        b = subprocess.Popen([sys.executable, "-I", PROMOTE, "--go"], env=self.e, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        a.communicate(), b.communicate()
        self.assertEqual(sorted([a.returncode, b.returncode])[0], 0)
        self.assertEqual(self.authority(), "5")

    # --- abort ---
    def test_abort_fences_the_hub_and_starts_clean(self):
        self.assertEqual(self.go("--go").returncode, 0)
        r = self.go("--go", "--abort")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.fence["role"], "fenced")
        self.assertFalse(self.flagged("clock-on"))
        self.assertTrue(os.path.exists(self.pdir + "/promote.state.aborted"))
        self.assertFalse(os.path.exists(self.pdir + "/promote.state"))
        self.assertEqual(self.authority(), "5")  # the epoch never goes down

    def test_abort_without_a_hub(self):
        r = self.go("--go", "--abort")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("nothing to fence", r.stdout)

    # --- fence-self ---
    def fence_self(self, db, hub_cmd=None, *args, **env):
        e = dict(os.environ, FENCE_DB=db, FENCE_STOP_CLOCK_CMD="sh -c 'echo clock >> %s/fs'" % self.d,
                 FENCE_STOP_HUB_CMD=hub_cmd or "sh -c 'echo hub >> %s/fs'" % self.d, SSH_ORIGINAL_COMMAND="touch %s/pwned" % self.d)
        e.update(env)
        return subprocess.run([sys.executable, "-I", FENCE_SELF] + list(args), env=e, capture_output=True, text=True, timeout=60)

    def make_db(self, fence=True):
        p = self.d + "/hub.db"
        c = sqlite3.connect(p)
        if fence:
            c.execute("CREATE TABLE fence (epoch INTEGER, role TEXT, since INTEGER)")
            c.execute("INSERT INTO fence VALUES (4, 'primary', 1)")
        c.execute("CREATE TABLE x (a)")
        c.commit()
        c.close()
        return p

    def test_fence_self_stops_units_and_sets_role(self):
        db = self.make_db()
        r = self.fence_self(db)
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "fenced"), r.stderr)
        self.assertEqual(open(self.d + "/fs").read().split(), ["clock", "hub"])
        self.assertEqual(sqlite3.connect(db).execute("SELECT role, epoch FROM fence").fetchone(), ("fenced", 4))
        self.assertFalse(os.path.exists(self.d + "/pwned"))  # SSH_ORIGINAL_COMMAND is never run
        self.assertEqual(self.fence_self(db).returncode, 0)  # idempotent

    def test_fence_self_hub_stop_fails_still_sets_role_and_says_so(self):
        db = self.make_db()
        r = self.fence_self(db, "sh -c 'exit 1'")
        self.assertEqual(r.returncode, 2)
        self.assertNotIn("fenced", r.stdout)
        self.assertEqual(sqlite3.connect(db).execute("SELECT role FROM fence").fetchone()[0], "fenced")

    def test_fence_self_old_db_without_fence_table_warns(self):
        r = self.fence_self(self.make_db(fence=False))
        self.assertEqual(r.returncode, 0)
        self.assertIn("warning", r.stdout)

    def test_fence_self_refuses_arguments(self):
        r = self.fence_self(self.make_db(), None, "stop")
        self.assertEqual(r.returncode, 1)
        self.assertFalse(os.path.exists(self.d + "/fs"))

    def test_fence_self_as_root_ignores_env_overrides(self):
        import importlib.machinery, importlib.util
        from unittest import mock
        loader = importlib.machinery.SourceFileLoader("fence_self_mod", FENCE_SELF)
        mod = importlib.util.module_from_spec(importlib.util.spec_from_loader("fence_self_mod", loader))
        loader.exec_module(mod)
        db = self.make_db()
        env = {"FENCE_STOP_CLOCK_CMD": "touch %s/pwned1" % self.d,
               "FENCE_STOP_HUB_CMD": "touch %s/pwned2" % self.d, "FENCE_DB": db}
        seen = []
        fake = mock.Mock(returncode=0, stdout="", stderr="")
        with mock.patch.dict(os.environ, env), mock.patch.object(mod.os, "geteuid", return_value=0), \
             mock.patch.object(mod.subprocess, "run", side_effect=lambda a, **k: seen.append(a) or fake), \
             mock.patch.object(mod, "set_fenced", side_effect=lambda d: seen.append(d)):
            self.assertEqual(mod.main([]), 0)
        self.assertEqual(seen, [["systemctl", "stop", "claude-hub.timer"],
                                ["systemctl", "stop", "claude-hub.service"], "/var/lib/claude-hub/hub.db"])


if __name__ == "__main__":
    unittest.main()
