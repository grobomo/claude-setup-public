#!/bin/bash
# #4125: route-start's run head and the shared prep script stay in step, and
# a fake remote run (the repo SessionStart hook) executes the prep.
# ROOT overrides the repo root (mutation checks).
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
D=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
# Steps that must stay in route-start's head (path, reason).
ALLOW='tools/gh-shim|#820 PATH shim, local only
tools/route-start-park|#2647 park needs the head fetch
tools/silent-watch|#1412 tracks the run pid
tools/run-worker-start-prep|the shared script itself
tools/pain-raise|default PAIN_CMD handed to the shared script'
head=$(python3 -I - "$D/tools/route-start" <<'P'
import sys, importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader("rs", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rs", l))
l.exec_module(m)
print(m.run_script(0, ""))
P
)
steps=$(printf '%s\n' "$head" | grep -oE '(tools|modules)/[A-Za-z0-9_./-]+' | sort -u)
ok "head names some steps" '[ -n "$steps" ]'
for s in $steps; do
  if printf '%s\n' "$ALLOW" | grep -q "^$s|"; then continue; fi
  ok "step $s is in the shared script" 'grep -qF "$s" "$D/tools/run-worker-start-prep"'
done
ok "head calls the shared script" 'printf "%s" "$head" | grep -q "om tools/run-worker-start-prep"'
# fake remote run: the hook runs the prep when claude -p is the parent
R=$T/repo; mkdir -p "$R/tools" "$R/modules/system/maintenance" "$R/modules/claude/continuous-work" "$R/modules/monitoring/disk-monitor" "$T/bin" "$T/home"
cp "$D/tools/run-worker-start-prep" "$R/tools/"
printf '#!/bin/sh\necho heal >> "$HOME/log"\n' > "$R/tools/heal-user-manager"
printf 'echo units >> "$HOME/log"\n' > "$R/modules/claude/continuous-work/install-worker-user-units.sh"
printf 'echo tmp >> "$HOME/log"\n' > "$R/modules/system/maintenance/clean-own-tmp.sh"
printf 'import os\nopen(os.environ["HOME"]+"/log","a").write("gzip\\n")\n' > "$R/modules/monitoring/disk-monitor/clean-claude-scratch.py"
# fake claude: a script named claude run with -p that runs the hook as its child
printf '#!/bin/sh\n"$CLAUDE_PROJECT_DIR/tools/run-worker-start-prep" --hook\nexit 0\n' > "$T/bin/claude"
chmod +x "$R"/tools/* "$T/bin/claude"
run() { HOME=$T/home CLAUDE_PROJECT_DIR=$R WORKER_PREP_FG=1 PATH=$T/bin:$PATH timeout 60 bash -c "$1" </dev/null >"$T/out" 2>&1; w=0; while [ "$(cat "$T/home/log" 2>/dev/null | wc -l)" -lt "${2:-0}" ] && [ $w -lt 50 ]; do sleep 0.1; w=$((w+1)); done; sleep 0.3; }
run 'CLAUDE_WORKER_RUN=1 claude -p x' 4
ok "marked remote run executes all 4 steps" '[ "$(sort "$T/home/log" | tr "\n" " ")" = "gzip heal tmp units " ]'
rm -f "$T/home/log" "$T/home/.local/state/claude-setup/scratch-gzip.stamp"
run 'claude x'
ok "interactive claude: no prep" '[ ! -e "$T/home/log" ]'
run 'claude -p x'
ok "claude -p ancestor without the worker marker: no prep" '[ ! -e "$T/home/log" ]'
run 'WORKER_PREP_DONE=1 CLAUDE_WORKER_RUN=1 claude -p x'
ok "route-start already ran it: no second prep" '[ ! -e "$T/home/log" ]'
# the real run head (what route-start sends): prep once in the head, and the
# claude -p it execs must not run it again through the hook (WORKER_PREP_DONE
# has to reach claude's environment, not only the prep command)
H=$T/home/claude-setup-public; mkdir -p "$H/tools" "$H/modules/system/maintenance" "$H/modules/claude/continuous-work" "$H/modules/monitoring/disk-monitor"
cp -r "$R"/tools/. "$H/tools/"; cp -r "$R"/modules/. "$H/modules/"
printf 'echo tmp >> "$HOME/log"\n' > "$H/modules/system/maintenance/clean-own-tmp.sh"
printf '#!/bin/sh\nexit 0\n' > "$H/tools/route-start-park"; cp "$H/tools/route-start-park" "$H/tools/silent-watch"
chmod +x "$H"/tools/*
rm -f "$T/home/log" "$T/home/.local/state/claude-setup/scratch-gzip.stamp"
CLAUDE_WORKER_RUN=1 HOME=$T/home CLAUDE_PROJECT_DIR=$H WORKER_PREP_FG=1 PATH=$T/bin:$PATH timeout 60 bash -c "$head" </dev/null >"$T/out" 2>&1
sleep 1
ok "route-start head: prep runs exactly once (4 lines)" '[ "$(sort "$T/home/log" | tr "\n" " ")" = "gzip heal tmp units " ]'
# worker-launch: run its real HEAD string with a fake claude and look at the
# environment claude gets (not a grep of the source line)
wl=$(python3 -I - "$D/modules/remote-workers/worker-launch" <<'P'
import sys, importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader("wl", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("wl", l))
l.exec_module(m)
print(m.HEAD)
P
)
mkdir -p "$T/bin2" "$T/home/claude-setup-public"
printf '#!/bin/sh\necho "marker=${CLAUDE_WORKER_RUN:-unset}" > "$HOME/wl-env"\n' > "$T/bin2/claude"; chmod +x "$T/bin2/claude"
env -u CLAUDE_WORKER_RUN HOME=$T/home PATH=$T/bin2:$PATH bash -c "$wl claude -p x" </dev/null >/dev/null 2>&1
ok "worker-launch HEAD: claude runs with CLAUDE_WORKER_RUN=1 in its environment" '[ "$(cat "$T/home/wl-env" 2>/dev/null)" = marker=1 ]'
printf 'exit 1\n' > "$R/modules/system/maintenance/clean-own-tmp.sh"
HOME=$T/home CLAUDE_PROJECT_DIR=$R WORKER_PREP_FG=1 PATH=$T/bin:$PATH bash -c 'CLAUDE_WORKER_RUN=1 claude -p x'
# shellcheck disable=SC2034  # rc is read in the eval string
rc=$?
sleep 1
ok "a failing step never fails the run" '[ $rc = 0 ]'
if [ "$fails" = 0 ]; then echo PASS; else echo "$fails failed"; cat "$T/out"; exit 1; fi
