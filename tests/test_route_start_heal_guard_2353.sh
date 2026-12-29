#!/bin/bash
# route-start (#2353): a worker tree without tools/heal-user-manager
# prints no "No such file" line; a tree with it still runs it.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/claude-setup-public; mkdir -p "$R/tools" "$T/bin"
for f in pain-raise silent-watch; do
  printf '#!/bin/sh\nexit 0\n' > "$R/tools/$f"
done
cp "$D/tools/run-worker-start-prep" "$R/tools/"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/systemd-run"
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
run() { HOME=$T PATH=$T/bin:$PATH PAIN_CMD=true SETTLE_S=0 timeout 60 bash -c "$s" </dev/null >"$T/out" 2>&1; }
run
ok "no heal file: no 'No such file'" '! grep -q "heal-user-manager" "$T/out"'
printf '#!/bin/sh\necho heal-ran >&2\n' > "$R/tools/heal-user-manager"
chmod +x "$R/tools/heal-user-manager"
run
ok "heal file present: it runs" 'grep -q heal-ran "$T/out"'
if [ "$fails" = 0 ]; then echo PASS; else echo "$fails failed"; cat "$T/out"; exit 1; fi
