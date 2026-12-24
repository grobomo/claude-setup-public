#!/bin/bash
# Test (#2650, part of #1728): the board follower is a fast-lane
# clock job: launcher, manifest, retired line, one transient unit
# capped by RuntimeMaxSec=120, REPO from board.env, no timer drafts.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
f=$R/modules/clock/user-jobs-fast.d/board-follow
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ -x "$f" ] && bash -n "$f" && ok executable || no "not executable"
sed -n 2p "$f" | grep -q '^# Clock user job (#' && ok header || no header
python3 -I -c 'import json,sys; assert json.load(open(sys.argv[1]))=={"every":5,"timeout":10}' "$f.json" \
  && ok manifest || no manifest
grep -qx 'board-follow clock 1728' "$R/modules/claude/continuous-work/retired-units.d/board-follow" \
  && ok retired || no "not retired"
ls "$R"/modules/ingest/follow.*.draft >/dev/null 2>&1 && no "drafts remain" || ok "drafts deleted"
grep -q 'systemctl' "$R/modules/phase5/install-phase5-units.sh" && no "installer enables a timer" || ok "installer enables no timer"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/bash\necho "$@" >>"$STUB_ARGS"\nwhile [ "${1#-}" != "$1" ]; do case $1 in -p|-E) shift;; esac; shift; done\nexec "$@"\n' >"$T/sdr"
printf '#!/bin/bash\n[ "$1" = claude-hub ] && echo "$3" >>"$STUB_CMDS"\n' >"$T/sg"
printf '#!/bin/bash\nexit "${STUB_ACTIVE:-3}"\n' >"$T/sc"
chmod +x "$T/sdr" "$T/sg" "$T/sc"
run() { HOME=$T/home STUB_ARGS=$T/args STUB_CMDS=$T/cmds SYSTEMD_RUN=$T/sdr SYSTEMCTL=$T/sc SG=$T/sg "$f" >/dev/null 2>&1; }
run; rc=$?; a=$(cat "$T/args" 2>/dev/null)
case $a in *"--unit=clock-board-follow-run"*"RuntimeMaxSec=120 "*) c=1;; *) c=0;; esac
[ $rc = 0 ] && [ $c = 1 ] && ! grep -q TimeoutStartSec "$T/args" && grep -q -- --no-block "$T/args" \
  && ok "transient unit, RuntimeMaxSec=120" || no "systemd-run args: $a"
m=$(cat "$T/cmds" 2>/dev/null)
case $m in *'board.env'*'follow.py follow'*'--repo $REPO'*'board-follow.since'*) ok "command reads board.env, repo from it";; *) no "command: $m";; esac
rm -f "$T/args"; STUB_ACTIVE=0 run
[ ! -e "$T/args" ] && ok "active run skips the tick" || no "active run not skipped"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
