#!/usr/bin/env python3
"""#2649: hub clients send this account's token (modules/hub/client_env.py).

The hub runs with a tokens file (not --test-mode), so a fixed token name such as
'replies-live' or 'cutover' gets 401. Each client must send client_env.token().
Also: a cut-over flip spooled while the hub was down reaches the journal, in
order, on the next flip that reaches the hub, and leaves the spool.
Run: python3 -I tests/hub/test_clients_account_token.py
"""
import importlib.util, json, os, secrets, shutil, socket, subprocess, sys, tempfile, threading, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
MOD = os.path.join(ROOT, "modules")
TOKEN = secrets.token_hex(16)  # made per run: no literal for the leak scan (#2649)
for d in ("hub", "cutover", "runner", "clock", "phase5"):
    sys.path.insert(0, os.path.join(MOD, d))
import client_env, cutover, heartbeat  # noqa: E402


def load(name, path):
    spec = importlib.util.spec_from_loader(name, importlib.machinery.SourceFileLoader(name, path))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


replies_live = load("replies_live", os.path.join(MOD, "phase5", "replies_live.py"))
merge_hub = load("merge_hub", os.path.join(MOD, "phase5", "merge_hub.py"))
tick = load("clock_tick", os.path.join(MOD, "clock", "tick.py"))
standin = load("pain_standin", os.path.join(MOD, "runner", "pain-standin"))


class T(unittest.TestCase):
    def setUp(self):
        self.old = dict(os.environ)
        self.dir = tempfile.mkdtemp(prefix="hub-tok-")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.sock = os.path.join(self.dir, "hub.sock")
        toks = os.path.join(self.dir, "tokens.json")
        with open(toks, "w") as f:
            json.dump({TOKEN: {"agent": "claude-test", "role": "manager"}}, f)
        tf = os.path.join(self.dir, "tok")
        with open(tf, "w") as f:
            f.write(TOKEN + "\n")
        for k in ("HUB_AGENT_TOKEN", "CUTOVER_HUB_SOCKET"):
            os.environ.pop(k, None)
        os.environ.update(HUB_TOKEN_FILE=tf, HUB_SOCKET=self.sock)
        self.st = os.path.join(self.dir, "state")
        self.proc = subprocess.Popen([sys.executable, os.path.join(MOD, "hub", "hub.py"),
                                      "--socket", self.sock, "--db", os.path.join(self.dir, "hub.db"),
                                      "--tokens", toks])
        for _ in range(100):
            try:
                with socket.socket(socket.AF_UNIX) as s:
                    s.connect(self.sock)
                return
            except OSError:
                threading.Event().wait(0.05)
        self.fail("hub did not start")

    def tearDown(self):
        self.proc.kill()
        self.proc.wait()
        os.environ.clear()
        os.environ.update(self.old)

    def test_fixed_name_is_refused(self):
        """The premise: the hub with a tokens file refuses a fixed name."""
        self.assertEqual(heartbeat.call(self.sock, "GET", "/events?limit=0", token="runner")[0], 401)

    def test_each_client_gets_200(self):
        self.assertEqual(heartbeat.call(self.sock, "GET", "/events?limit=0")[0], 200)
        self.assertEqual(replies_live.HubClient(self.sock).get("/journal?task=x")[0], 200)
        tick.Hub(self.sock).call("GET", "/events?limit=0")  # raises HubError on 401
        self.assertEqual(cutover._hub(self.sock, "GET", "/journal?task=x")[0], 200)
        self.assertEqual(cutover.set_word("replies", "shadow", self.st), "journal")
        lines, _ = standin.poll(self.sock, 0)
        self.assertIsInstance(lines, list)
        st, _ = heartbeat.call(self.sock, "POST", "/verdicts",
                               {"sha": "abc123", "verdict": "approve"})
        self.assertEqual(st, 201)
        self.assertEqual(merge_hub.hub_answer("abc123", self.sock), "ok")

    def test_spooled_flip_reaches_journal_on_next_flip(self):
        dead = os.path.join(self.dir, "none.sock")
        self.assertEqual(cutover.set_word("review", "shadow", self.st, sock=dead), "spool")
        self.assertEqual(cutover.set_word("review", "new", self.st, sock=dead), "spool")
        self.assertEqual(cutover.set_word("review", "retired", self.st), "journal")
        st, out = heartbeat.call(self.sock, "GET", "/journal?task=cutover:review")
        self.assertEqual(st, 200)
        self.assertEqual([e["body"]["to"] for e in out["entries"]], ["shadow", "new", "retired"])
        with open(os.path.join(self.st, "cutover", "spool.jsonl")) as f:
            self.assertEqual(f.read(), "")

    def test_hub_down_mid_spool_keeps_order(self):
        """A spooled line the hub does not take stays, and the new flip goes after it."""
        dead = os.path.join(self.dir, "none.sock")
        cutover.set_word("builds", "shadow", self.st, sock=dead)
        self.assertEqual(cutover.set_word("builds", "new", self.st, sock=dead), "spool")
        with open(os.path.join(self.st, "cutover", "spool.jsonl")) as f:
            self.assertEqual([json.loads(x)["body"]["to"] for x in f], ["shadow", "new"])


if __name__ == "__main__":
    unittest.main()
