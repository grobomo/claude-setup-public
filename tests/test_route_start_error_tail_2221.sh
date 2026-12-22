#!/bin/bash
# #2221: route-start keeps the LAST line of a callee's traceback
# (error_tail), not the head. RS=path overrides route-start (mutation).
D=$(cd "$(dirname "$0")/.." && pwd)
RS=${RS:-$D/tools/route-start}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/sec" <<'F'
#!/bin/bash
for i in $(seq 1 29); do echo "  File \"x$i.py\", line $i, in f" >&2; done
echo "sqlite3.OperationalError: database is locked" >&2
exit 1
F
chmod +x "$T/sec"
out=$(ROUTE_SECRETARY_CMD="$T/sec" python3 -I - "$RS" 2>&1 <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("rs", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rs", l))
l.exec_module(m)
m.own_pr = lambda *a: ({"number": 1}, "head")
try:
    m.wake_prompt("claude3", "7", "u")
except SystemExit as e:
    print("exit", e.code)
PY
)
fail=0
[[ $out == *"database is locked"* ]] && echo "ok   last line kept" \
  || { echo "FAIL last line: $out"; fail=1; }
[[ $out == *"exit 1"* ]] && echo "ok   exit code unchanged" \
  || { echo "FAIL exit: $out"; fail=1; }
exit $fail
