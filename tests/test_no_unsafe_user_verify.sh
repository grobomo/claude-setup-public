#!/usr/bin/env bash
# No script may run `systemd-analyze --user verify` against the
# live user bus (#360, lesson 41): it replaces
# /run/user/UID/systemd/private and `systemctl --user` stops
# working. Safe form: XDG_RUNTIME_DIR=DIR on the same line, DIR a
# trap-cleaned mktemp -d (an inline $(mktemp -d) leaks, #1016).
# The typed-command hook cannot see inside scripts; this can.
# Also flags `systemd-run --user` in test files (*/tests/*.sh): a
# test must not touch the live user bus (#363). A line is allowed if
# it has XDG_RUNTIME_DIR= or the opt-in ALLOW_LIVE_USER_BUS, or the
# file stubs systemd-run (bin/systemd-run).
# Usage: test_no_unsafe_user_verify.sh [ROOT]
set -u
root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
self=$(basename "$0")
a='systemd-analyze'
bad=$(grep -rnE --include='*.sh' "${a}[^;&|]*(--user[^;&|]*verify|verify[^;&|]*--user)" "$root" 2>/dev/null |
  grep -v "XDG_RUNTIME_DIR=" |
  grep -v "/$self:" |
  grep -v "test_block_user_systemd_verify.sh:" |
  grep -vE '^[^:]*:[0-9]+:[[:space:]]*#')
r='systemd-run'
bad_run=$(grep -rnE --include='*.sh' "${r}[^;&|]*--user" "$root" 2>/dev/null |
  grep -E '/tests/[^:]*:' |
  grep -v "XDG_RUNTIME_DIR=" |
  grep -v "ALLOW_LIVE_USER_BUS" |
  grep -v "/$self:" |
  grep -vE '^[^:]*:[0-9]+:[[:space:]]*#' |
  while IFS= read -r l; do
    # a test that puts a fake systemd-run on PATH is safe
    grep -q 'bin/systemd-run' "${l%%:*}" || echo "$l"
  done)
# Python tests (#1814): a call that starts systemd-analyze (verify,
# --user) or systemd-run (--user) in a subprocess/os.system call, as one
# string or as list tokens on nearby lines, needs env= in the same
# call and XDG_RUNTIME_DIR in the file. Scratch dir only.
bad_py=$(python3 -I - "$root" "$self" <<'PYEOF'
import os, re, sys
root, me = sys.argv[1], sys.argv[2]
RUN = re.compile(r"subprocess\.|os\.system|os\.popen|Popen|check_output|check_call")
for dp, dn, fn in os.walk(root):
    dn[:] = [d for d in dn if d not in (".git", "node_modules")]
    for f in fn:
        if not f.endswith(".py") or f.startswith("block-user"):
            continue
        p = os.path.join(dp, f)
        try:
            L = open(p, errors="replace").read().split("\n")
        except OSError:
            continue
        has_xdg = any("XDG_RUNTIME_DIR" in x for x in L)
        for i, x in enumerate(L):
            if x.lstrip().startswith("#"):
                continue
            ana = "systemd-analyze" in x
            run = "systemd-run" in x and "/tests/" in p.replace("\\", "/")
            if not (ana or run):
                continue
            pre = "\n".join(L[max(0, i - 2):i + 1])
            win = "\n".join(L[i:i + 5])
            if not RUN.search(pre):
                continue
            if "--user" not in win or (ana and "verify" not in win):
                continue
            if "ALLOW_LIVE_USER_BUS" in win:
                continue
            if not ("env=" in win and has_xdg):
                print("%s:%d:%s" % (p, i + 1, x.strip()))
PYEOF
)
if [ -n "$bad_py" ]; then
  echo "FAIL: python test runs systemd-analyze verify --user or systemd-run --user without env= (scratch XDG_RUNTIME_DIR):"
  echo "$bad_py"
  exit 1
fi
if [ -n "$bad_run" ]; then
  echo "FAIL: test uses systemd-run --user on the live bus:"
  echo "$bad_run"
  exit 1
fi
if [ -n "$bad" ]; then
  echo "FAIL: unguarded verify --user (use XDG_RUNTIME_DIR=\$T/xdg, T a trap-cleaned mktemp -d):"
  echo "$bad"
  exit 1
fi
echo "PASS: no unguarded systemd-analyze --user verify in *.sh or *.py, no live systemd-run --user in tests"
