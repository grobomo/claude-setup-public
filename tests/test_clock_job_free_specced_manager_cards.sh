#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2034
# Test for the clock user job free-specced-manager-cards (#4110): a fake
# board of cards, a fake route-act; only the clean specced card is relabelled.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d/free-specced-manager-cards"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
cat >"$T/board.json" <<'J'
[{"number":1,"title":"spec","body":"x\nPlan: do it","comments":[]},
 {"number":2,"title":"spec gsu","body":"Plan: run gsu","comments":[]},
 {"number":3,"title":"no spec","body":"idea","comments":[]},
 {"number":4,"title":"spec in comment","body":"x","comments":[{"body":"Plan: a"}]},
 {"number":5,"title":"given back","body":"Plan: a","comments":[{"body":"w ended without a PR (failure 2 of 2)"}]},
 {"number":6,"title":"Manager step: x","body":"Plan: a","comments":[]}]
J
printf '#!/bin/bash\ncat %s/board.json\n' "$T" >"$T/gh"
printf '#!/bin/bash\necho "$@" >>%s/acts\n' "$T" >"$T/act"
chmod +x "$T/gh" "$T/act"
run() { GH="$T/gh" ROUTE_ACT="$T/act" BOARD_CONFIG=/nonexistent HOME="$T" "$J" "$@"; }
rm -f "$T/acts"; out=$(run)
chk "relabels only cards 1 and 4" "[ \"\$(cat '$T/acts')\" = \"\$(printf 'relabel 1\nrelabel 4')\" ]"
chk "log line says where Plan: was" "echo \"\$out\" | grep -q '#4 relabelled.*Plan: in comment'"
rm -f "$T/acts"; out=$(run --dry-run)
chk "dry run relabels none" "[ ! -e '$T/acts' ]"
chk "dry run prints picks" "echo \"\$out\" | grep -q 'would relabel #1 (Plan: in body)'"
rm -f "$T/acts"; MAX_PER_RUN=1 run >/dev/null
chk "cap of 1" "[ \"\$(cat '$T/acts')\" = 'relabel 1' ]"
echo "passed $P, failed $F"
[ "$F" = 0 ]
