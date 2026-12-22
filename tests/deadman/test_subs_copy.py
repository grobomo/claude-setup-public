#!/usr/bin/env python3
"""Tests for the push-subs.json copy to the VPS (#2078, decision 0171):
deadman-subs-record (VPS forced command) and send-push-subs (main host).
The sender's ssh command is replaced by the recorder itself, so the whole
path runs here; the copy must pass the webpush: backend's read_secret.
"""
import json, os, shutil, stat, subprocess, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
DM = os.path.join(ROOT, "modules", "deadman")
REC = os.path.join(DM, "deadman-subs-record")
SEND = os.path.join(DM, "send-push-subs")
sys.path.insert(0, DM)
import channels  # noqa: E402

SUB = {"endpoint": "https://push.example.org/abc",
       "keys": {"p256dh": "BOrx" + "A" * 80, "auth": "x9Ty_-k3Q2aaaaaaaaaaaa"}}


def rec(data, path, extra_env=None):
    env = dict(os.environ, DEADMAN_SUBS_FILE=path, SSH_ORIGINAL_COMMAND="touch /tmp/never", **(extra_env or {}))
    if isinstance(data, (list, dict)):
        data = json.dumps(data)
    if isinstance(data, str):
        data = data.encode()
    return subprocess.run([sys.executable, "-I", REC], input=data, env=env, capture_output=True)


class Record(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.f = os.path.join(self.d, "vps", "push-subs.json")

    def test_good_list_written_0600_and_readable_by_backend(self):
        r = rec([SUB, dict(SUB, endpoint="https://push.example.org/def")], self.f)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(stat.S_IMODE(os.stat(self.f).st_mode), 0o600)
        self.assertEqual(len(json.loads(channels.read_secret(self.f))), 2)

    def test_bad_inputs_refused_old_file_kept(self):
        self.assertEqual(rec([SUB], self.f).returncode, 0)
        before = open(self.f).read()
        bad = [
            [], {"endpoint": "x"}, "not json", b"\xff\xfe",
            [dict(SUB, endpoint="http://push.example.org/a")],
            [dict(SUB, endpoint="https://a b")],
            [dict(SUB, extra=1)],
            [dict(SUB, keys={"p256dh": "short", "auth": SUB["keys"]["auth"]})],
            [dict(SUB, keys={"p256dh": "A" * 80, "auth": "bad chars!!!!"})],
            [dict(SUB, keys=dict(SUB["keys"], more="x" * 20))],
            [SUB] * 21,
            json.dumps([SUB]) + " " * 70000,
        ]
        for b in bad:
            r = rec(b, self.f)
            self.assertEqual(r.returncode, 2, b if not isinstance(b, list) or len(b) < 5 else "21 subs")
            self.assertIn(b"refused", r.stderr)
        self.assertEqual(open(self.f).read(), before)
        self.assertFalse(os.path.exists("/tmp/never"))

    def test_symlink_tmp_not_followed(self):
        os.makedirs(os.path.dirname(self.f))
        target = os.path.join(self.d, "victim")
        open(target, "w").write("keep\n")
        os.symlink(target, self.f + ".tmp")
        self.assertEqual(rec([SUB], self.f).returncode, 0)
        self.assertEqual(open(target).read(), "keep\n")


class Send(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.src = os.path.join(self.d, "push-subs.json")
        self.dst = os.path.join(self.d, "vps", "push-subs.json")
        self.calls = os.path.join(self.d, "calls")
        # stand-in for ssh: count the call, then run the forced command
        self.cmd = "sh -c 'echo x >> %s; exec %s -I %s'" % (self.calls, sys.executable, REC)
        open(self.src, "w").write(json.dumps([SUB]))

    def send(self, cmd=None):
        env = dict(os.environ, PUSH_SUBS_FILE=self.src, DEADMAN_SUBS_FILE=self.dst,
                   DEADMAN_SUBS_SEND_CMD=cmd or self.cmd)
        return subprocess.run([sys.executable, "-I", SEND], env=env, capture_output=True, text=True)

    def n_calls(self):
        return len(open(self.calls).readlines()) if os.path.exists(self.calls) else 0

    def test_send_once_then_unchanged_then_change_sent(self):
        r = self.send()
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "send-push-subs: sent"), r.stderr)
        self.assertEqual(json.loads(channels.read_secret(self.dst)), [SUB])
        self.assertEqual(self.send().stdout.strip(), "send-push-subs: unchanged")
        self.assertEqual(self.n_calls(), 1)
        two = [SUB, dict(SUB, endpoint="https://push.example.org/new")]
        open(self.src, "w").write(json.dumps(two))
        self.assertEqual(self.send().returncode, 0)
        self.assertEqual(self.n_calls(), 2)
        self.assertEqual(json.loads(channels.read_secret(self.dst)), two)

    def test_refused_send_is_retried(self):
        open(self.src, "w").write("[]")
        r = self.send()
        self.assertEqual(r.returncode, 1)
        self.assertIn("VPS refused", r.stderr)
        self.send()
        self.assertEqual(self.n_calls(), 2)  # no .sent mark after a failure

    def test_missing_setup(self):
        self.assertEqual(self.send(cmd=" ").returncode, 2)
        os.unlink(self.src)
        self.assertEqual(self.send().returncode, 2)


if __name__ == "__main__":
    unittest.main(verbosity=1)
