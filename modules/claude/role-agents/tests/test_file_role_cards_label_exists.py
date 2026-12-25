#!/usr/bin/env python3
"""test_file_role_cards_label_exists.py (#3013): a label that already
exists is ok: one create call, no --force, no edit, card still added.
Another error still fails. Fake gh/board/secretary.
Run: python3 -I test_file_role_cards_label_exists.py ; exit 1 on FAIL."""
import json, os, shutil, subprocess, sys, tempfile

D = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = tempfile.mkdtemp()
GH = ('echo "$@" >> "$FAKE/gh.log"\n'
      'case "$1 $2" in "label create") echo "label with name \\"$3\\" '
      'already exists; use `--force` to update" >&2; exit 1;; esac')
try:
    def run(gh):
        for f in ("gh.log", "board.log"):
            if os.path.exists(T + "/" + f):
                os.unlink(T + "/" + f)
        for n, body in (("board", 'echo "$@" >> "$FAKE/board.log"; '
                         'case "$1" in add) echo "filed #7";; esac'),
                        ("sec", ":"), ("gh", gh)):
            p = os.path.join(T, n)
            open(p, "w").write("#!/bin/sh\n" + body + "\n")
            os.chmod(p, 0o755)
        env = dict(os.environ, BOARD=T + "/board", SECRETARY=T + "/sec",
                   GH=T + "/gh", CI_REPO="o/code", REPO="o/board",
                   STATE_DIR=T + "/state", FAKE=T)
        cards = [{"key": "job-aaa1", "title": "CI: job-aaa1 fails",
                  "body": "b", "labels": ["ci"]}]
        subprocess.run(["python3", "-I", D + "/file-role-cards.py", "ci"],
                       input=json.dumps({"cards": cards}), env=env,
                       capture_output=True, text=True)
        rd = lambda f: open(T + "/" + f).read().splitlines() \
            if os.path.exists(T + "/" + f) else []
        return rd("gh.log"), rd("board.log")

    calls, board = run(GH)
    made = sorted(c.split()[2] for c in calls if c.startswith("label create"))
    res = [made == ["ci", "manager", "role:ci"],
           len(calls) == 3 and not any("--force" in c or "edit" in c
                                       for c in calls),
           any(b.startswith("add") for b in board)]
    calls, board = run(GH.replace("already exists", "boom"))
    res.append(not any(b.startswith("add") for b in board))
    for ok, msg in zip(res, ("one create per label",
                             "no --force, no edit call",
                             "card still added", "other error: no card")):
        print(("ok   " if ok else "FAIL ") + msg)
    sys.exit(0 if all(res) else 1)
finally:
    shutil.rmtree(T, True)
