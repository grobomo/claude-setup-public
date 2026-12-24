#!/usr/bin/env python3
"""#2727: hub /messages content never reaches a push channel.

Static scan of modules/ (not modules/hub, not modules/clock, not tests,
not docs). A file that talks to /messages must not also touch a channel
or Web Push code. The push-capable files are pinned to an allowed list,
so a new sender fails here until someone reads it (R23: only deadman
alerts push).
"""
import os, re, sys, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
MODS = os.path.join(ROOT, "modules")
SKIP_TOP = {"hub", "clock"}
HUB = re.compile(r"/messages")
PUSH = re.compile(r"import channels|from channels|channels\.deliver|\bdeliver\(|"
                  r"WebPushChannel|deadline_push|webpush|send_push")
# Files that may send to a channel or push (each reads no hub message).
ALLOWED_PUSH = {
    "modules/comms-app/deadline_push.py",
    "modules/comms-app/serve-comms-app.py",
    "modules/deadman/channels.py",
    "modules/deadman/deadman-check",
    "modules/deadman/deadman-record",
    "modules/deadman/deadman-subs-record",
    "modules/deadman/send-push-subs",
    "modules/restore/alert-preflight-failed",
}


def files():
    for dp, dn, fn in os.walk(MODS):
        rel = os.path.relpath(dp, ROOT).split(os.sep)
        if len(rel) > 1 and rel[1] in SKIP_TOP:
            dn[:] = []
            continue
        dn[:] = [d for d in dn if d not in ("tests", "__pycache__")]
        for f in fn:
            if f.endswith((".md", ".json", ".pyc")):
                continue
            p = os.path.join(dp, f)
            try:
                with open(p, encoding="utf-8") as fh:
                    yield os.path.relpath(p, ROOT), fh.read()
            except (UnicodeDecodeError, OSError):
                continue


class T(unittest.TestCase):
    def test_no_file_reads_hub_and_pushes(self):
        bad = [p for p, t in files() if HUB.search(t) and PUSH.search(t)]
        self.assertEqual(bad, [], "reads /messages and pushes: %s" % bad)

    def test_push_files_are_the_allowed_list(self):
        got = {p for p, t in files() if PUSH.search(t)}
        extra = got - ALLOWED_PUSH
        self.assertEqual(extra, set(), "new push-capable files: review, then add: %s" % sorted(extra))

    def test_scan_sees_files(self):
        names = {p for p, _ in files()}
        self.assertIn("modules/deadman/channels.py", names)
        self.assertIn("modules/pain/notify_gate.py", names)  # a /messages reader is scanned


if __name__ == "__main__":
    unittest.main()
