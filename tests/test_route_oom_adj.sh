#!/bin/bash
# #811: route-start runs the worker's claude through
# `choom -n 600 --` (ROUTE_OOM_ADJ). Fake gh, as-worker, choom and
# claude on PATH; nothing real is started.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=${ROUTE_START:-$ROOT/tools/route-start}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/nochoom" "$T/home/claude-setup-public"
cat > "$T/bin/gh" <<G
#!/bin/bash
case "\$1 \$2" in
  "api user") echo owner ;;
  "issue view") cat "$T/issue.json" ;;
  *) exit 1 ;;
esac
G
cat > "$T/bin/choom" <<G
#!/bin/bash
echo "\$*" >> "$T/choom.log"
[ "\$1" = -n ] && shift 2
[ "\$1" = -- ] && shift
exec "\$@"
G
cat > "$T/bin/claude" <<G
#!/bin/bash
echo started >> "$T/claude.log"
G
cat > "$T/aw" <<'G'
#!/bin/bash
shift 2
exec "$@"
G
chmod +x "$T"/bin/* "$T/aw"
# a PATH without the fake choom (and without a real one)
for c in bash timeout cat echo; do ln -s "$(command -v $c)" "$T/nochoom/$c"; done
ln -s "$T/bin/claude" "$T/nochoom/claude"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' > "$T/board.env"
echo '{"state":"OPEN","title":"t","body":"b","labels":[{"name":"worker-ok"}],"comments":[]}' > "$T/issue.json"
# the run script does `cd ~/claude-setup-public`: CI has no such dir
export HOME=$T/home GH=$T/bin/gh BOARD_CONFIG=$T/board.env BOARD_CMD="" \
  ROUTE_OUT=$T/ro ROUTE_OWNER=owner STATE_DIR=$T/st \
  SECRETARY_DB=$T/none.db ROUTE_SCOPE="" AS_WORKER=$T/aw
unset ROUTE_OOM_ADJ ROUTE_PROMPT_ONLY
go() { rm -f "$T/choom.log" "$T/claude.log"
  out=$(env "$@" "$PY" -I "$SRC" claude2 7 2>&1)
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    [ -s "$T/claude.log" ] && break; sleep 0.2; done; }
PY=$(command -v python3)
P=$T/bin:$PATH
go PATH="$P"
check "T1 default: choom -n 600 -- timeout .. claude" 'grep -q "^-n 600 -- timeout .* claude " "$T/choom.log" && [ -s "$T/claude.log" ]'
go PATH="$P" ROUTE_OOM_ADJ=0
check "T2 ROUTE_OOM_ADJ=0: no choom, claude starts" '[ ! -e "$T/choom.log" ] && [ -s "$T/claude.log" ]'
go PATH="$P" ROUTE_OOM_ADJ=
check "T3 empty: no choom, claude starts" '[ ! -e "$T/choom.log" ] && [ -s "$T/claude.log" ]'
go PATH="$P" ROUTE_OOM_ADJ=300
check "T4 value 300 is passed" 'grep -q "^-n 300 --" "$T/choom.log"'
go PATH="$P" ROUTE_OOM_ADJ=abc
check "T5 junk value: no choom, claude starts, logged" '[ ! -e "$T/choom.log" ] && [ -s "$T/claude.log" ] && echo "$out" | grep -q "not 0..1000"'
go PATH="$T/nochoom"
check "T6 choom missing: claude still starts, one log line" '[ ! -e "$T/choom.log" ] && [ -s "$T/claude.log" ] && grep -q "choom missing" "$T/ro/7.err"'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
