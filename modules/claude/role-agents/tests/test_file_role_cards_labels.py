#!/usr/bin/env python3
"""test_file_role_cards_labels.py (#3002): the filer creates every
label a card passes, once per run. Fake gh/board/secretary.
Run: python3 -I test_file_role_cards_labels.py ; exit 1 on FAIL."""
import json, os, shutil, subprocess, sys, tempfile

D = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = tempfile.mkdtemp()
try:
    for n, body in (("board", 'case "$1" in add) echo "filed #7";; esac'),
                    ("sec", ":"), ("gh", 'echo "$@" >> "$FAKE/gh.log"')):
        p = os.path.join(T, n)
        open(p, "w").write("#!/bin/sh\n" + body + "\n")
        os.chmod(p, 0o755)
    env = dict(os.environ, BOARD=T + "/board", SECRETARY=T + "/sec",
               GH=T + "/gh", CI_REPO="o/code", REPO="o/board",
               STATE_DIR=T + "/state", FAKE=T)
    cards = [{"key": k, "title": "CI: " + k + " fails", "body": "b",
              "labels": ["ci"]} for k in ("job-aaa1", "job-bbb2")]
    subprocess.run(["python3", "-I", D + "/file-role-cards.py", "ci"],
                   input=json.dumps({"cards": cards}), env=env,
                   capture_output=True, text=True)
    calls = open(T + "/gh.log").read().splitlines() if os.path.exists(T + "/gh.log") else []
    made = [c.split()[2] for c in calls if c.startswith("label create")]
    ok = sorted(made) == ["ci", "manager", "role:ci"]
    print(("ok   " if ok else "FAIL ") + "one create per label: %s" % made)
    sys.exit(0 if ok else 1)
finally:
    shutil.rmtree(T, True)
