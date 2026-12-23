#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# wiki/queue/2360.steps (#2360): the plan builds, and the pinned
# files import with python3 -I (1) alone in an empty tree, so a
# missing pin fails everywhere, and (2) copied over a copy of
# /opt/claude-setup when this host has one (the real target).
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/2360.steps
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
mapfile -t PINS < <(awk '$1=="gsu-file"{print $2}' "$D/$S")
ok "pins: check-steps-pins passes" '"$D/tools/check-steps-pins" --root "$D" "$D/$S" >/dev/null'
ok "pins: each hash matches the file" 'awk '\''$1=="gsu-file"{print $4"  "$2}'\'' "$D/$S" | (cd "$D" && sha256sum -c --quiet)'
for f in modules/hub/routes.py modules/pain/responder.py modules/clock/tick.py; do
  ok "pins: $f is pinned" 'printf "%s\n" "${PINS[@]}" | grep -qx "$f"'
done
ok "no cutover or phase5 pins" '! printf "%s\n" "${PINS[@]}" | grep -q "cutover\|phase5\|\.service$"'
ok "catalog.json is not pinned (sensors not in /opt yet)" '! printf "%s\n" "${PINS[@]}" | grep -qx modules/pain/catalog.json'
ok "last line restarts the hub" '[ "$(tail -1 "$D/$S")" = "/opt/claude-setup/modules/hub/install-hub.sh claude" ]'
# plan builds through approval-queue on a throwaway repo
R=$T/repo; mkdir -p "$R"
for f in $S wiki/queue/allowlist.txt "${PINS[@]}"; do
  mkdir -p "$R/$(dirname "$f")"; cp -p "$D/$f" "$R/$f"
done
g() { git -C "$R" "$@"; }
git init -q --bare "$T/o.git"
g init -q -b main && g remote add origin "$T/o.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
out=$(APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/plans STATE_DIR=$T/state \
  REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec \
  GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan 2360 2>&1); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
# import each pinned .py from a tree
imports() {  # TREE LABEL
  for f in "${PINS[@]}"; do
    case $f in *.py) ;; *) continue ;; esac
    m=$(basename "$f" .py)
    o=$(cd "$T" && python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); __import__(sys.argv[2])' "$1/$(dirname "$f")" "$m" 2>&1); r=$?
    ok "$2: import $f" '[ $r = 0 ] || { printf "%s\n" "$o" | tail -2; false; }'
  done
}
put() { for f in "${PINS[@]}"; do mkdir -p "$1/$(dirname "$f")"; cp -p "$D/$f" "$1/$f"; done; }
put "$T/alone"; imports "$T/alone" "pins alone"
O=${OPT_TREE:-/opt/claude-setup}
if [ -r "$O/modules/hub/hub.py" ]; then
  mkdir -p "$T/opt"; cp -rp "$O/modules" "$T/opt/"
  put "$T/opt"; imports "$T/opt" "over /opt copy"
else
  echo "skip: no readable $O (CI): /opt overlay not checked"
fi
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
