#!/usr/bin/env python3
"""board_day1.py: the day-1 board import in one run, and T0 for the follower (#2681, part of #1728).
Run: python3 -I board_day1.py --socket HUB --repo OWNER/REPO [--board-cmd PATH] [--dry-run]
Steps (plan rebuild-phase-5, "Board import"): T0 = now (ISO UTC) before the first read; read every
open card (REST issues through `gh api`, the column from `board cards-json`; read only) into an
export file (mode 600); import_board main pass; follow.py field pass and catch-up from T0;
verify.py with --since T0. Only a verify with zero mismatches writes T0 to the state file
(dir 700, file 600, temp file then rename), which is what `follow.py follow` reads. A state file that
already exists: stop, change nothing. --dry-run prints counts and writes nothing (no hub call).
Exit 0 = done, 1 = refused or mismatch or error (no state file), 2 = catch-up churn (no state file).
The column is added in this file's reader: follow.read_board has none, so the plain follower
would see column None (see the README note)."""
import argparse
import json
import os
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import follow  # noqa: E402
import import_board  # noqa: E402
import verify  # noqa: E402

STATE = os.path.join(os.path.expanduser("~"), ".local", "state", "claude-hub", "board-follow.since")


def now_iso():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def columns(board_cmd):
    """card number -> column (Status), from `board cards-json` (a read)."""
    r = subprocess.run(board_cmd.split() + ["cards-json"], capture_output=True, text=True)
    if r.returncode != 0:
        raise import_board.HubError("board cards-json: %s" % r.stderr.strip()[:200])
    return {c["number"]: c.get("status") for c in json.loads(r.stdout or "[]")}


def make_reader(board_cmd):
    """follow.read_board plus the column; same call shape as read_board(repo, since=None)."""
    def reader(repo, since=None):
        cards = follow.read_board(repo, since)
        cols = columns(board_cmd)
        for c in cards:
            c["column"] = cols.get(c["number"])
        return cards
    return reader


def write_private(path, text):
    """Directory 700, temp file 600, then rename."""
    d = os.path.dirname(path)
    os.makedirs(d, mode=0o700, exist_ok=True)
    os.chmod(d, 0o700)
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)


def export_of(cards):
    """Cards in the shape import_board.load and follow.card_of both read."""
    out = [dict(c, state="open", deadline=None, links=None) for c in cards]
    return json.dumps({"cards": out}, indent=1) + "\n"


def run(sock, repo, state_file, export_file, board_cmd, dry=False, log=print):
    if os.path.exists(state_file):
        log("import-board-to-hub: %s exists: the import was done; nothing changed" % state_file)
        return 1
    t0 = now_iso()  # before the first read: a card changed after this is caught up
    reader = make_reader(board_cmd)
    cards = reader(repo)
    by_col = {}
    for c in cards:
        by_col[c["column"]] = by_col.get(c["column"], 0) + 1
    log("T0=%s open_cards=%d columns: %s" % (t0, len(cards), " ".join(
        "%s=%d" % (k, v) for k, v in sorted(by_col.items(), key=lambda x: str(x[0])))))
    if dry:
        log("dry run: nothing written")
        return 0
    write_private(export_file, export_of(cards))
    exp = import_board.load(export_file)
    made = import_board.import_cards(sock, exp)
    changed = follow.apply(sock, [follow.card_of(i) for i in exp])
    log("main pass: %d tasks created, %d fields updated" % (made, len(changed)))
    try:
        follow.catchup(sock, repo, t0, reader=reader, log=log)
    except follow.Churn as e:
        log("FAIL import-board-to-hub: %s; no state file written" % e)
        return 2
    if verify.verify(sock, repo, t0, reader=reader, log=log):
        log("FAIL import-board-to-hub: verify found mismatches; no state file written")
        return 1
    write_private(state_file, t0 + "\n")
    log("done: T0 %s written to %s" % (t0, state_file))
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--socket", default="/run/claude-hub/hub.sock")
    ap.add_argument("--repo", required=True)
    ap.add_argument("--board-cmd", default="board", help="command that answers `cards-json`")
    ap.add_argument("--state-file", default=STATE)
    ap.add_argument("--export-file", default=None, help="default: board-export.json beside the state file")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args(argv)
    exp = a.export_file or os.path.join(os.path.dirname(a.state_file), "board-export.json")
    try:
        return run(a.socket, a.repo, a.state_file, exp, a.board_cmd, a.dry_run)
    except (import_board.HubError, OSError, KeyError, ValueError, TypeError) as e:
        print("FAIL import-board-to-hub: %s" % e, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
