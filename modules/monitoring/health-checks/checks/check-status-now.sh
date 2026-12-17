#!/bin/sh
# check-status-now.sh [GRACE_S] (#522, part of #224): the board's Now
# column must match the Claudes' fresh task lines (the #166 bug: the
# status line and the board disagreed). Same rule as `board sync-now`
# (#219): now_numbers() from record-claude-status.py, same status dirs
# (CLAUDE_STATUS_DIRS, else that key in the board config).
# Fails, naming each mismatch, when:
#  - a fresh task line names #N and #N is not in Now (Verify and Done
#    are fine: sync-now leaves those, #380);
#  - a Now card has had no fresh task line for GRACE_S (default 1800)
#    seconds. The grace covers sync lag: Now is re-synced at most
#    every 15 min (wake-idle-claude.sh), and sync-now keeps a card 30
#    min after its line is gone (NOW_GRACE_MIN, #968), so a card can
#    lawfully sit in Now up to ~45 min; checks.conf passes 3600.
# Board unreadable (error, timeout) -> ok, output says skipped.
# Test hooks: STATUS_NOW_BOARD (board command), STATUS_NOW_TIME
# (epoch s), STATE_DIR (status files), BOARD_CONFIG.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
export ROOT="$here/../../../.."
export GRACE="${1:-1800}"
exec python3 -I -B -c '
import importlib.util, os, re, subprocess, sys, time
root, grace = os.environ["ROOT"], float(os.environ["GRACE"])
now = float(os.environ.get("STATUS_NOW_TIME") or time.time())
board = os.environ.get("STATUS_NOW_BOARD") or root + "/tools/board"
if "CLAUDE_STATUS_DIRS" not in os.environ:  # as tools/board now_numbers
    cfg = os.environ.get("BOARD_CONFIG") or os.path.expanduser(
        "~/.config/claude-setup/board.env")
    try:
        for line in open(cfg, encoding="utf-8"):
            k, _, v = line.strip().partition("=")
            if k.strip() == "CLAUDE_STATUS_DIRS":
                os.environ["CLAUDE_STATUS_DIRS"] = v.strip()
    except OSError:
        pass
spec = importlib.util.spec_from_file_location("rcs",
    root + "/modules/claude/continuous-work/record-claude-status.py")
rcs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rcs)
fresh = dict((str(n), who) for n, who in rcs.now_numbers(now))
recent = {str(n) for n, _ in rcs.now_numbers(now - grace)} | set(fresh)
try:
    p = subprocess.run([board, "list", "Now", "Verify", "Done"],
                       capture_output=True, text=True, timeout=15,
                       stdin=subprocess.DEVNULL,
                       env=dict(os.environ, BOARD_STALE_OK="1"))  # #792
    if p.returncode:
        raise OSError((p.stderr or p.stdout).strip()[:80] or "exit %d" % p.returncode)
except (OSError, subprocess.SubprocessError) as e:
    print("skipped: cannot read the board (%s)" % e); sys.exit(0)
col = {}
for line in p.stdout.splitlines():
    m = re.match(r"#(\d+) \[([^]]*)\]", line)  # "(copy N min old)" never matches
    if m: col[m.group(1)] = m.group(2)
bad = []
for n, who in sorted(fresh.items(), key=lambda x: int(x[0])):
    if col.get(n) not in ("Now", "Verify", "Done"):
        bad.append("#%s (task line of %s) not in Now" % (n, who))
now_cards = sorted((n for n, s in col.items() if s == "Now"), key=int)
for n in now_cards:
    if n not in recent:
        bad.append("#%s in Now, no task line for %ds" % (n, grace))
if bad:
    print("status vs Now: " + "; ".join(bad)); sys.exit(1)
print("Now matches: %d cards, %d fresh task lines" % (len(now_cards), len(fresh)))
'
