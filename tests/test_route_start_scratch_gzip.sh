#!/bin/bash
# route-start (#2449): the start script runs the transcript gzip
# cleaner at most once per 24 h per user (stamp file). Fake HOME,
# fake cleaner that logs one line per run.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/claude-setup-public; C=$R/modules/monitoring/disk-monitor
mkdir -p "$R/tools" "$C" "$T/bin"
for f in pain-raise silent-watch; do
  printf '#!/bin/sh\nexit 0\n' > "$R/tools/$f"
done
cp "$D/tools/run-worker-start-prep" "$R/tools/"
printf 'import sys\nopen(sys.argv[0]+".log","a").write("run\\n")\n' > "$C/clean-claude-scratch.py"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/claude"
chmod +x "$R"/tools/* "$T"/bin/*
s=$(python3 -I - "$D/tools/route-start" <<'P'
import sys, importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader("rs", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rs", l))
l.exec_module(m)
print(m.run_script(0, ""))
P
)
# shellcheck disable=SC2034  # used in eval strings
L=$C/clean-claude-scratch.py.log
S=$T/.local/state/claude-setup/scratch-gzip.stamp
go() { HOME=$T PATH=$T/bin:$PATH PAIN_CMD=true SETTLE_S=0 timeout 60 bash -c "$s" </dev/null >"$T/out" 2>&1; sleep 1; }
go
ok "first start runs the cleaner" '[ "$(wc -l < "$L")" = 1 ]'
ok "stamp written" '[ -f "$S" ]'
go
ok "second start within 24 h: no run" '[ "$(wc -l < "$L")" = 1 ]'
touch -d '25 hours ago' "$S"
go
ok "after the stamp ages: runs again" '[ "$(wc -l < "$L")" = 2 ]'
if [ "$fails" = 0 ]; then echo PASS; else echo "$fails failed"; cat "$T/out"; exit 1; fi
