"""Runner unit drafts match the systemd spike (#2724, spike #2718).

Parses the lines (always) and runs systemd-analyze verify on copies when available.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SVC = os.path.join(ROOT, "modules/runner/runner.service.draft")
TMR = os.path.join(ROOT, "modules/runner/runner.timer.draft")
HOWTO = "wiki/howto/claude-p-in-unit-spike.md"


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def keys(text):
    """Non-comment 'Key=value' lines as a list of (section, key, value)."""
    out, sec = [], None
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        m = re.match(r"\[(\w+)\]$", line)
        if m:
            sec = m.group(1)
            continue
        k, _, v = line.partition("=")
        out.append((sec, k, v))
    return out


class Drafts(unittest.TestCase):
    def test_service_lines(self):
        k = keys(read(SVC))
        self.assertTrue(any(s == "Service" and n == "User" and v for s, n, v in k), "User= missing")
        mem = [v for s, n, v in k if s == "Service" and n == "MemoryMax"]
        self.assertTrue(mem and re.fullmatch(r"\d+[KMGT]", mem[0]), "MemoryMax= missing or odd: %r" % mem)
        self.assertTrue(any(n == "Environment" and v.startswith("HOME=") for _, n, v in k), "HOME= missing")
        self.assertTrue(any(n == "WorkingDirectory" for _, n, v in k), "WorkingDirectory= missing")

    def test_killmode_process(self):
        # Decision 0229 (a): runs must outlive the oneshot pass (lesson 2048).
        k = keys(read(SVC))
        km = [v for s, n, v in k if s == "Service" and n == "KillMode"]
        self.assertEqual(km, ["process"], "KillMode=process missing in [Service]: %r" % km)

    def test_comment_points_at_howto(self):
        self.assertIn(HOWTO, read(SVC))
        self.assertTrue(os.path.exists(os.path.join(ROOT, HOWTO)))

    def test_timer_lines(self):
        k = keys(read(TMR))
        self.assertTrue(any(n == "OnUnitActiveSec" for _, n, v in k))
        self.assertTrue(any(n == "WantedBy" and v == "timers.target" for _, n, v in k))

    def test_still_drafts(self):
        self.assertTrue(read(SVC).startswith("# DRAFT"))
        self.assertTrue(read(TMR).startswith("# DRAFT"))

    @unittest.skipUnless(shutil.which("systemd-analyze"), "no systemd-analyze")
    def test_systemd_analyze_verify(self):
        with tempfile.TemporaryDirectory() as d:
            for src, name in ((SVC, "runner.service"), (TMR, "runner.timer")):
                with open(os.path.join(d, name), "w", encoding="utf-8") as f:
                    f.write(read(src).replace("USER", "root"))
            r = subprocess.run(["systemd-analyze", "verify", os.path.join(d, "runner.service"),
                                os.path.join(d, "runner.timer")],
                               capture_output=True, text=True, timeout=30)
            bad = [l for l in (r.stdout + r.stderr).splitlines()
                   if re.search(r"Unknown (key|section)|Invalid|Failed to parse|Assignment outside", l)]
            self.assertEqual(bad, [], "\n".join(bad))


if __name__ == "__main__":
    unittest.main()
