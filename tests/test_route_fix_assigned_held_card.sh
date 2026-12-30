#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4288: the REAL route-start (prompt-only mode, fake gh) on a card that
# has manager+blocked labels: a fix run for the assigned worker passes,
# another worker and a plain start are refused. R=path overrides route-start.
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-"$D/tools/route-start"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: ${OUT: -600}"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/state/ASSIGN" "$T/out"
echo 99 >"$T/state/ASSIGN/claude2"
cat >"$T/bin/gh" <<'G'
#!/bin/bash
case "$1 $2" in
  "api user") echo owner ;;
  "issue view") echo '{"state":"OPEN","title":"t","body":"b","comments":[],"labels":[{"name":"pinned"},{"name":"process"},{"name":"blocked"},{"name":"manager"}]}' ;;
  "pr view") echo '{"number":7,"state":"OPEN","baseRefName":"main","headRefName":"'"$WK"'/99-x","isCrossRepository":false}' ;;
  *) exit 1 ;;
esac
G
cat >"$T/bin/prs" <<'G'
#!/bin/bash
echo '[{"url":"https://github.com/o/p/pull/7","fix":"conflict"}]'
G
chmod +x "$T/bin/gh" "$T/bin/prs"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' >"$T/board.env"
U=https://github.com/o/p/pull/7
# shellcheck disable=SC2034  # rc is read in chk strings
rs() { WK=$1; shift; OUT=$(env WK=$WK GH="$T/bin/gh" BOARD_CONFIG="$T/board.env" BOARD_CMD="" \
  ROUTE_PRS_CMD="$T/bin/prs" ROUTE_OUT="$T/out" STATE_DIR="$T/state" ROUTE_OWNER=owner \
  ROUTE_PROMPT_ONLY=1 python3 -I "$R" "$@" 2>&1); rc=$?; }
rs claude2 claude2 99 --fix $U
chk "A1 --fix by the assigned worker prints a prompt" '[ $rc = 0 ] && [[ $OUT == *claude2* ]]'
rs claude3 claude3 99 --fix $U
chk "A2 --fix by another worker is refused" '[ $rc = 2 ] && [[ $OUT == *"has a manager label"* ]]'
rs claude2 claude2 99
chk "A3 a plain start is refused" '[ $rc = 2 ] && [[ $OUT == *"has a manager label"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
