#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval-ed strings
# #1089: route-start adds `--effort LEVEL` to the worker's claude
# when ROUTE_EFFORT (claude-wake.env) is a level; unset, empty or
# junk = no flag; unset = low (#1104). Fake gh, as-worker and claude; nothing real runs.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=${ROUTE_START:-$ROOT/tools/route-start}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() {
  if eval "$2"; then echo "PASS  $1"; pass=$((pass+1))
  else echo "FAIL  $1"; echo "      out: $out"
    echo "      args: $(cat "$T/claude.log" 2>/dev/null)"
    fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/home/claude-setup-public"
cat > "$T/bin/gh" <<G
#!/bin/bash
case "\$1 \$2" in
  "api user") echo owner ;;
  "issue view") cat "$T/issue.json" ;;
  *) exit 1 ;;
esac
G
# the fake claude logs its arguments
cat > "$T/bin/claude" <<G
#!/bin/bash
echo "args: \$*" >> "$T/claude.log"
G
cat > "$T/aw" <<'G'
#!/bin/bash
shift 2
printf '%s\n' "$*" >> "$AWLOG"
exec "$@"
G
chmod +x "$T"/bin/* "$T/aw"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' > "$T/board.env"
echo '{"state":"OPEN","title":"t","body":"b","labels":[],"comments":[]}' \
  > "$T/issue.json"
export HOME=$T/home GH=$T/bin/gh BOARD_CONFIG=$T/board.env \
  BOARD_CMD="" ROUTE_OUT=$T/ro ROUTE_OWNER=owner STATE_DIR=$T/st \
  SECRETARY_DB=$T/none.db ROUTE_SCOPE="" AS_WORKER=$T/aw \
  ROUTE_OOM_ADJ=0 AWLOG=$T/aw.log
unset ROUTE_EFFORT ROUTE_PROMPT_ONLY
PY=$(command -v python3)
P=$T/bin:$PATH
# go [VAR=..]: start a worker run on card 7, wait for the fake claude
go() { rm -f "$T/claude.log"
  out=$(env PATH="$P" "$@" "$PY" -I "$SRC" claude2 7 2>&1)
  for _ in $(seq 20); do
    [ -s "$T/claude.log" ] && break; sleep 0.2; done; }
A=$T/claude.log
go
check "unset (E1): routine default, --effort low (#1104)" \
  'grep -q -- "-p .*--effort low\$" "$A"'
go ROUTE_EFFORT=off
check "off (E1b): no --effort" \
  '[ -s "$A" ] && ! grep -q -- --effort "$A"'
go ROUTE_EFFORT=
check "empty (E2): no --effort" \
  '[ -s "$A" ] && ! grep -q -- --effort "$A"'
go ROUTE_EFFORT=low
check "low (E3): --effort low" \
  'grep -q -- "-p .*--effort low\$" "$A"'
go ROUTE_EFFORT=Medium
check "Medium (E4): case folded to medium" \
  'grep -q -- "--effort medium\$" "$A"'
go "ROUTE_EFFORT=low; touch $T/pwned"
check "junk (shell text) (E5): no flag, logged, no injection" \
  '[ -s "$A" ] && ! grep -q -- --effort "$A" &&
   [ ! -e "$T/pwned" ] && echo "$out" | grep -q "is not one of"'
go ROUTE_EFFORT=xhigh ROUTE_OOM_ADJ=
check "xhigh, choom off (E6): --effort xhigh" \
  'grep -q -- "--effort xhigh\$" "$A"'
EF=$T/st/status/claude2.effort
go
check "effort file: low when ROUTE_EFFORT unset (#2796)" \
  'grep -q "\"level\": \"low\"" "$EF" && grep -q "\"time\"" "$EF"'
go ROUTE_EFFORT=off
check "effort file: default when off (#2796)" \
  'grep -q "\"level\": \"default\"" "$EF" && [ ! -e "$EF.tmp" ]'
go
check "start script runs the shared prep (clean-own-tmp #1986, #4125)" \
  'grep -q "run-worker-start-prep" "$T/aw.log"'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
