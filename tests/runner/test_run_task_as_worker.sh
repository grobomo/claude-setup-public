#!/bin/bash
# Tests #2270: run-task --account starts claude through as-worker.
# Checks the env arguments, the prlimit limit, and that no hub socket
# reaches the worker. A fake as-worker mimics sudo (strips the env).
# Usage: bash tests/runner/test_run_task_as_worker.sh
set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
RT=${RUN_TASK_PATH:-$ROOT/modules/runner/run-task}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
mkdir "$T/bin"
# fake as-worker: log args, drop the env like sudo, run the rest
cat >"$T/aw" <<X
#!/bin/bash
printf '%s\n' "\$@" >$T/aw.args
shift 2
exec env -i PATH=$T/bin:/usr/bin:/bin "\$@"
X
# fake claude: record its env and its address-space limit
cat >"$T/bin/claude" <<X
#!/bin/bash
env >$T/claude.env
grep 'Max address space' /proc/self/limits >$T/claude.lim
X
chmod +x "$T/aw" "$T/bin/claude"
cat >"$T/t.py" <<'X'
import importlib.machinery, importlib.util, json, os, subprocess, sys
ld = importlib.machinery.SourceFileLoader("rt", os.environ["RT"])
rt = importlib.util.module_from_spec(importlib.util.spec_from_loader("rt", ld))
ld.exec_module(rt)
role = json.load(open(os.path.join(os.path.dirname(os.environ["RT"]), "roles", "builder.json")))
env = {"CLAUDE_ROLE": "builder", "TASK_ID": "t1", "RUN_ID": "r-1",
       "RUN_DIR": "/tmp/rd", "HUB_SOCKET": "/tmp/hub.sock"}
argv = rt.build_argv(role, "BRIEF", "/tmp/s.json", ("claude2", "run-r-1"), env)
subprocess.run(argv, env={"PATH": os.environ["PATH"]}, cwd="/")
print(" ".join(argv))
X
RT=$RT RUN_TASK_AS_WORKER=$T/aw python3 -I "$T/t.py" >"$T/argv.txt" 2>&1
for kv in CLAUDE_ROLE=builder TASK_ID=t1 RUN_ID=r-1 RUN_DIR=/tmp/rd; do
  grep -qx "$kv" "$T/aw.args" && ok "arg $kv" || bad "arg $kv"
  grep -qx "$kv" "$T/claude.env" && ok "env $kv reaches claude" || bad "env $kv"
done
grep -q HUB_SOCKET "$T/aw.args" && bad "hub socket in args" || ok "no hub socket in args"
grep -q HUB_SOCKET "$T/claude.env" && bad "hub socket in env" || ok "no hub socket in env"
grep -qx claude2 <(sed -n 1p "$T/aw.args") && ok "account claude2" || bad "account"
grep -q 'Max address space *2147483648' "$T/claude.lim" && ok "address space limit 2G" || bad "limit: $(cat "$T/claude.lim" 2>&1)"
grep -q systemd-run "$T/argv.txt" && bad "systemd-run used" || ok "no systemd-run"
grep -q ' timeout ' "$T/argv.txt" && ok "timeout kept" || bad "timeout"
exit $fail
