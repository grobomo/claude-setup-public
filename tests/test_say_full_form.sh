#!/bin/bash
# shellcheck disable=SC2016
# #766: machine callers of `secretary say` pass OWNER/NAME#N, never a
# bare #N (the #761 guard refuses a bare #N when another watched repo
# has an item with that number). Fake secretary = the guard.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "     out: ${out:-}"; fail=$((fail+1)); fi; }
# fake secretary: refuse a bare #N like the real guard, else log args
cat > "$T/sec" <<'S'
#!/bin/bash
for a in "$@"; do
  if [[ $a =~ ^#[0-9]+$ ]]; then echo "refused: $a is ambiguous" >&2; exit 2; fi
done
echo "$*" >> "$SAYLOG"
S
chmod +x "$T/sec"
export SAYLOG=$T/say.log SECRETARY_CMD=$T/sec REPO=o/board APPROVAL_QUEUE_TEST=1 HOME=$T/home
mkdir -p "$T/home"

# approval-queue: note() (line 489 before the fix)
out=$(python3 -I - "$D/tools/approval-queue" <<'P' 2>&1
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("aq", l))
l.exec_module(m)
m.note(7, "hello")
P
)
t "AQ1 approval-queue note says o/board#7" 'grep -q "say --no-ask --as L4 service o/board#7 hello" "$SAYLOG"'
rm -f "$SAYLOG"

# approval-queue: no board repo known -> refuse, never a bare #N
out=$(REPO='' python3 -I - "$D/tools/approval-queue" <<'P' 2>&1
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("aq", l))
l.exec_module(m)
m.board_repo()
P
)
t "AQ2 approval-queue with no repo: dies, no bare say" '[[ $out == *"set REPO="* ]] && [ ! -e "$SAYLOG" ]'

# approval-queue post: ask goes to OWNER/NAME#N (#768)
printf '## #12 A card\n' > "$T/plan.md"
out=$("$D/tools/approval-queue" post "$T/plan.md" 9 2>&1)
t "AQ3 approval-queue post says o/board#9" \
  'grep -q -- "say --as claude o/board#9 -F" "$SAYLOG"'
rm -f "$SAYLOG"

# grep test: no machine caller builds a bare #N for say.
bad=$(cd "$D" && grep -rnI -A1 '"say"' tools modules 2>/dev/null \
  | grep -vE '/tests?/|^tools/secretary' \
  | grep -E '"say".*(f"#\{|"#" *\+)|^[^ ]+-[0-9]+-[[:space:]]*(f"#\{|"#" *\+)' || true)
out=$bad
t "G1 no bare f\"#{..} / \"#\"+ passed to say" '[ -z "$bad" ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
