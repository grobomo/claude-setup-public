#!/bin/bash
# shellcheck disable=SC2016  # eval strings
# route-start (#2287): the worker's start script runs
# tools/heal-user-manager once, before claude. Stubs: systemctl
# --user refuses until a Reexecute; the bus answers.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/claude-setup-public; mkdir -p "$R/tools" "$T/bin"
cp "$D/tools/heal-user-manager" "$R/tools/"
for f in pain-raise silent-watch; do
  printf '#!/bin/sh\nexit 0\n' > "$R/tools/$f"
done
cp "$D/tools/run-worker-start-prep" "$R/tools/"
cat > "$T/bin/systemctl" <<S
#!/bin/sh
[ -e $T/healed ] && { echo running; exit 0; }
echo "Failed to connect to user scope bus via local transport: Connection refused" >&2; exit 1
S
cat > "$T/bin/busctl" <<S
#!/bin/sh
case "\$*" in *Reexecute*) echo reexec >> $T/calls; : > $T/healed ;; esac
exit 0
S
printf '#!/bin/sh\nexit 0\n' > "$T/bin/systemd-run"
printf '#!/bin/sh\necho claude-ran >> %s/calls\n' "$T" > "$T/bin/claude"
chmod +x "$R"/tools/* "$T"/bin/*
s=$(python3 -I - "$D/tools/route-start" <<'P'
import sys, importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader("rs", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rs", l))
l.exec_module(m)
print(m.run_script(0, ""))
P
)
HOME=$T PATH=$T/bin:$PATH PAIN_CMD=true SETTLE_S=0 timeout 60 bash -c "$s" </dev/null >"$T/out" 2>&1
ok "heal ran Reexecute once" '[ "$(grep -c reexec "$T/calls")" = 1 ]'
ok "heal before claude" '[ "$(head -1 "$T/calls")" = reexec ]'
ok "claude still started" 'grep -q claude-ran "$T/calls"'
if [ "$fails" = 0 ]; then echo PASS; else echo "$fails failed"; cat "$T/out"; exit 1; fi
