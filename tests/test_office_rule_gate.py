"""#4321: office watchdog rule gate (hermetic, fake everything)."""
import json, os, shutil, subprocess, sys, tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CHK = os.path.join(ROOT, "modules/claude/office-watchdog/check-office.py")
NOW = 1_800_000_000


class Gate(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.sd = os.path.join(self.t, "state")
        self.td = os.path.join(self.t, "tr")
        for d in ("status", "ASSIGN", self.td):
            os.makedirs(os.path.join(self.sd, d) if d != self.td else d)
        self.sent = os.path.join(self.t, "sent.txt")
        sec = os.path.join(self.t, "sec")
        open(sec, "w").write('#!/bin/sh\necho "$*" >> %s\n' % self.sent)
        os.chmod(sec, 0o755)
        lab = os.path.join(self.t, "lab")
        open(lab, "w").write('#!/bin/sh\n[ -f %s/down ] && exit 1\n'
                             'cat %s/labels.$1\n' % (self.t, self.t))
        os.chmod(lab, 0o755)
        wa = os.path.join(self.t, "wa")
        open(wa, "w").write("#!/bin/sh\nexit 0\n")
        os.chmod(wa, 0o755)
        self.env = dict(os.environ, STATE_DIR=self.sd, TRANSCRIPT_DIR=self.td,
                        SECRETARY_CMD=sec, RULE_LABELS_CMD=lab, WORKER_ALARM_CMD=wa,
                        CLAUDE_LOCK=os.path.join(self.t, "lock"), HOME=self.t,
                        WATCHDOG_NOW=str(NOW), BOARD_CONFIG=os.path.join(self.t, "none"))

    def task(self, text, labels):
        json.dump({"task": text}, open(os.path.join(self.sd, "status/claude.json"), "w"))
        n = text.split()[0][1:]
        open(os.path.join(self.t, "labels." + n), "w").write("\n".join(labels) + "\n")

    def call(self, name, inp, at=-60, result=None, tid="t1"):
        """A tool_use at NOW+at; result = tool_result text that follows."""
        ts = time.strftime("%Y-%m-%dT%H:%M:%S.000Z", time.gmtime(NOW + at))
        with open(os.path.join(self.td, "s.jsonl"), "a") as f:
            f.write(json.dumps({"timestamp": ts, "message": {"content": [
                {"type": "tool_use", "id": tid, "name": name, "input": inp}]}}) + "\n")
            if result is not None:
                f.write(json.dumps({"timestamp": ts, "message": {"content": [
                    {"type": "tool_result", "tool_use_id": tid, "content": result}]}}) + "\n")

    def run_(self, now=NOW):
        e = dict(self.env, WATCHDOG_NOW=str(now))
        subprocess.run([sys.executable, "-I", CHK], env=e, capture_output=True, check=True)
        try:
            return open(self.sent).read().splitlines()
        except OSError:
            return []

    def keys(self):
        p = os.path.join(self.sd, "manager-rules.log")
        return [json.loads(x)["rule"] for x in open(p)] if os.path.exists(p) else []

    def test_a_worker_ok_card(self):
        self.task("#9 fix x", ["manager", "worker-ok"])
        out = self.run_()
        self.assertEqual(self.keys(), ["rule:worker-card"])
        self.assertEqual(len([x for x in out if "rule:worker-card" in x]), 1)

    def test_b_part_of_assigned(self):
        self.task("#9 thing (part of #7)", ["manager"])
        open(os.path.join(self.sd, "ASSIGN/claude3"), "w").write("7\n")
        self.run_()
        self.assertEqual(self.keys(), ["rule:assigned-work"])

    def test_c_sudo(self):
        self.task("#9 x", ["manager"])
        self.call("Bash", {"command": "sudo dnf install foo"})
        self.run_()
        self.assertEqual(self.keys(), ["rule:root"])

    def test_m_hook_denied_sudo_not_a_break(self):
        """#4952: a sudo the PreToolUse hook refused never ran."""
        self.task("#9 x", ["manager"])
        self.call("Bash", {"command": "sudo dnf install foo"}, tid="a",
                  result="PreToolUse:Bash hook error: [python3 block-sudo-probes.py]: no")
        self.call("Bash", {"command": "sudo ls"}, tid="b", at=-50,
                  result=[{"type": "text", "text": "PreToolUse:Bash hook error: [x]"}])
        self.run_()
        self.assertEqual(self.keys(), [])

    def test_n_allowed_sudo_is_a_break(self):
        self.task("#9 x", ["manager"])
        self.call("Bash", {"command": "sudo ls"}, result="ok\nPreToolUse:Bash hook error")
        self.run_()
        self.assertEqual(self.keys(), ["rule:root"])

    def test_o_call_after_pass_start_counted_once(self):
        """#4952: a call stamped after now waits for the next pass."""
        self.task("#9 x", ["manager"])
        self.call("Bash", {"command": "sudo ls"}, at=+20)
        self.run_()
        self.assertEqual(self.keys(), [])
        self.run_(NOW + 300)
        self.assertEqual(self.keys(), ["rule:root"])
        self.run_(NOW + 600)
        self.assertEqual(self.keys(), ["rule:root"])

    def test_d_edit_tools(self):
        self.task("#9 x", ["worker-ok"])
        self.call("Edit", {"file_path": "/h/repo/tools/x"})
        self.run_()
        self.assertIn("rule:manager-manages", self.keys())

    def test_i_quoted_sudo_ignored(self):
        self.task("#9 x", ["manager"])
        self.call("Bash", {"command": "echo 'ask for sudo here'; grep -r \"sudo \" x"})
        self.call("Bash", {"command": "cat <<EOF\nsudo dnf install\nEOF"})
        self.run_()
        self.assertEqual(self.keys(), [])

    def test_j_sudo_after_pipe(self):
        self.task("#9 x", ["manager"])
        self.call("Bash", {"command": "ls && sudo rm x"})
        self.run_()
        self.assertEqual(self.keys(), ["rule:root"])

    def test_k_default_dir(self):
        """TRANSCRIPT_DIR unset: the manager's dir under HOME."""
        self.task("#9 x", ["manager"])
        repo = os.path.realpath(os.path.join(ROOT))
        d = os.path.join(self.t, ".claude/projects", "".join(c if c.isalnum() else "-" for c in repo))
        os.makedirs(d)
        self.td = d
        self.call("Bash", {"command": "sudo ls"})
        del self.env["TRANSCRIPT_DIR"]
        self.run_()
        self.assertEqual(self.keys(), ["rule:root"])

    def test_l_dst_time(self):
        """TZ with daylight time: a call 60 s old still counts."""
        self.task("#9 x", ["manager"])
        self.call("Bash", {"command": "sudo ls"})
        self.env["TZ"] = "America/New_York"
        self.run_()
        self.assertEqual(self.keys(), ["rule:root"])

    def test_e_clean(self):
        self.task("#9 x", ["manager"])
        self.call("Bash", {"command": "ls /etc"})
        self.call("Edit", {"file_path": "/h/repo/wiki/x.md"})
        self.assertEqual(self.run_(), [])
        self.assertEqual(self.keys(), [])

    def test_f_once_per_6h(self):
        self.task("#9 x", ["manager", "worker-ok"])
        self.assertEqual(len(self.run_()), 1)
        self.assertEqual(len(self.run_(NOW + 600)), 1)  # logged again, not sent
        self.assertEqual(len(self.run_(NOW + 7 * 3600)), 2)

    def test_g_gh_down(self):
        self.task("#9 x", ["manager", "worker-ok"])
        open(os.path.join(self.t, "down"), "w").close()
        self.assertEqual(self.run_(), [])
        log = open(os.path.join(self.sd, "watchdog.log")).read()
        self.assertEqual(log.count("rule_skip"), 1)

    def test_h_facts(self):
        self.task("#9 x", ["manager", "worker-ok"])
        self.run_()
        r = subprocess.run([sys.executable, "-I", CHK, "--facts"], env=self.env,
                           capture_output=True, text=True)
        self.assertEqual(r.stdout.strip(), "Manager rule breaks 24h: 1 (top: rule:worker-card)")


if __name__ == "__main__":
    unittest.main()
