#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4716: a FLAG answer on the card reaches fix runs (conflict rebase, change
# request) and wake runs, not only a fresh start. Real route-start, fake gh.
# R=path overrides route-start (used by the mutation check).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-"$D/tools/route-start"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: ${OUT: -500}"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/state/ASSIGN" "$T/out"
echo 99 >"$T/state/ASSIGN/claude2"
cat >"$T/bin/gh" <<'G'
#!/bin/bash
case "$1 $2" in
  "api user") echo owner ;;
  "issue view") echo '{"state":"OPEN","title":"t","body":"b","comments":[{"author":{"login":"owner"},"body":"[claude] Answer to your FLAG: CARD-IS-MET-XYZZY"}],"labels":[{"name":"pinned"},{"name":"process"}]}' ;;
  "pr view") echo '{"number":7,"state":"OPEN","baseRefName":"main","headRefName":"claude2/99-x","isCrossRepository":false}' ;;
  *) exit 1 ;;
esac
G
cat >"$T/bin/prs" <<'G'
#!/bin/bash
echo '[{"url":"https://github.com/o/p/pull/7","fix":"conflict"}]'
G
cat >"$T/bin/sec" <<'G'
#!/bin/bash
printf 'an item\nITEMS 5\n'
G
chmod +x "$T/bin/gh" "$T/bin/prs" "$T/bin/sec"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' >"$T/board.env"
U=https://github.com/o/p/pull/7
# shellcheck disable=SC2034  # rc is read in chk strings
rs() { OUT=$(env GH="$T/bin/gh" BOARD_CONFIG="$T/board.env" BOARD_CMD="" \
  ROUTE_PRS_CMD="$T/bin/prs" ROUTE_SECRETARY_CMD="$T/bin/sec" ROUTE_OUT="$T/out" \
  STATE_DIR="$T/state" ROUTE_OWNER=owner ROUTE_PROMPT_ONLY=1 python3 -I "$R" "$@" 2>&1); rc=$?; }
rs claude2 99 --fix $U
chk "A1 fix (rebase) run holds the answer" '[ $rc = 0 ] && [[ $OUT == *CARD-IS-MET-XYZZY* ]]'
rs claude2 99 --wake $U
chk "A2 wake run holds the answer" '[ $rc = 0 ] && [[ $OUT == *CARD-IS-MET-XYZZY* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
