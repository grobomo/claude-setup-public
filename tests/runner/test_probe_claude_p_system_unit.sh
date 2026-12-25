#!/bin/bash
# shellcheck disable=SC2016,SC2317  # eval strings
# tests/runner/test_probe_claude_p_system_unit.sh (#2782)
# Runs modules/runner/probe-claude-p-system-unit.sh NOT as root with
# fake systemd-run, systemctl and claude on PATH.
set -u
D=$(cd "$(dirname "$0")/../.." && pwd)
S=$D/modules/runner/probe-claude-p-system-unit.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
mkdir "$T/bin"
cat > "$T/bin/claude" <<'X'
#!/bin/sh
echo OK
X
# Fake systemd-run: logs argv, runs the command, prints what the real
# one prints. FAKE_1G=fail makes the 1G run fail.
cat > "$T/bin/systemd-run" <<'X'
#!/bin/sh
echo "systemd-run $*" >> "$LOG"
mem=""; for a; do case $a in MemoryMax=*) mem=${a#MemoryMax=};; esac; done
while [ $# -gt 0 ]; do case $1 in -p) shift 2;; -*) shift;; *) break;; esac; done
echo "unit-up" > "$STATE"
if [ "$mem" = 64M ]; then
  echo "Finished with result: oom-kill"; echo "Memory peak: 64M"; exit 1
fi
if [ "${FAKE_1G:-}" = fail ]; then
  echo "Finished with result: exit-code"; exit 1
fi
"$@"; echo "Finished with result: success"; echo "Memory peak: 200M"
X
cat > "$T/bin/systemctl" <<'X'
#!/bin/sh
echo "systemctl $*" >> "$LOG"
case $1 in
  status) [ -s "$STATE" ] && exit 0; exit 4;;
  stop) : > "$STATE";;
esac
X
chmod +x "$T/bin/"*
me=$(id -un)
go() { : > "$T/log"; PATH=$T/bin:$PATH LOG=$T/log STATE=$T/state \
  PROBE_TEST=1 "$@" > "$T/out" 2>&1; echo $? > "$T/rc"; }
rc() { cat "$T/rc"; }

: > "$T/state"; go sh "$S" "$me"
ok "good run exits 0" '[ "$(rc)" = 0 ]'
ok "1G run uses User, MemoryMax, WorkingDirectory" "grep -q -- '--wait --pipe --collect --unit=plan-claude-p -p User=$me -p MemoryMax=1G -p WorkingDirectory=' '$T/log'"
ok "every run has MemorySwapMax=0" "[ \$(grep -c -- '-p MemorySwapMax=0' '$T/log') = \$(grep -c '^systemd-run' '$T/log') ]"
ok "1G lines: OK, peak, success" "grep -qx OK '$T/out' && grep -q 'Memory peak: 200M' '$T/out' && grep -q 'result: success' '$T/out'"
ok "64M run shows oom-kill" "grep -q 'MemoryMax=64M' '$T/log' && grep -q 'result: oom-kill' '$T/out'"
ok "says PROBE OK" "grep -q 'PROBE OK' '$T/out'"
ok "cleanup: stop and reset-failed" "grep -qx 'systemctl stop plan-claude-p' '$T/log' && grep -qx 'systemctl reset-failed plan-claude-p' '$T/log'"

: > "$T/state"; FAKE_1G=fail go sh "$S" "$me"
ok "failed 1G run exits 1" '[ "$(rc)" = 1 ] && grep -q "PROBE FAILED" "$T/out"'
ok "cleanup after a failed run" "grep -qx 'systemctl reset-failed plan-claude-p' '$T/log' && grep -q '4 = gone' '$T/out' && grep -q 'status rc 4' '$T/out'"

: > "$T/state"; go sh "$S" no-such-user-2782
ok "missing user refused" '[ "$(rc)" = 1 ] && grep -q "no such user" "$T/out" && ! grep -q systemd-run "$T/log"'

echo up > "$T/state"; go sh "$S" "$me"
ok "left-over unit refused, nothing run" '[ "$(rc)" = 1 ] && grep -q "exists" "$T/out" && ! grep -q systemd-run "$T/log"'

: > "$T/state"; ln -s "$S" "$T/link"; go sh "$T/link" "$me"
ok "symlinked script refused" '[ "$(rc)" = 1 ] && grep -q "symlink" "$T/out"'

: > "$T/state"; go env -u PROBE_TEST sh "$S" "$me"
ok "without PROBE_TEST as non-root: refused" '[ "$(rc)" = 1 ] && grep -q "run as root" "$T/out"'

ok "steps file: no unpinned dependency" 'python3 -I "$D/tools/check-steps-pins" --root "$D" "$D/wiki/queue/2782.steps" >/dev/null'
ok "steps file sha256 matches the script" '[ "$(awk '"'"'$1=="gsu-file"{print $4}'"'"' "$D/wiki/queue/2782.steps")" = "$(sha256sum "$S" | cut -d" " -f1)" ]'

[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
