#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# tests/runner/test_read_worker_user_bus.sh (#2814)
# Runs modules/runner/read-worker-user-bus.sh NOT as root, with fakes.
# Also checks wiki/queue/2814.steps (pin, allowlist, pins check).
set -u
D=$(cd "$(dirname "$0")/../.." && pwd)
S=$D/modules/runner/read-worker-user-bus.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
mkdir "$T/bin"
cat > "$T/bin/id" <<'F'
#!/bin/sh
if [ "${2:-}" = claude2 ]; then echo 1002; exit 0; fi
if [ -n "${2:-}" ]; then exit 1; fi
exec /usr/bin/id "$@"
F
cat > "$T/bin/runuser" <<'F'
#!/bin/sh
echo "runuser $*" >> "$LOG"
[ "$1" = -u ] && shift 2; [ "$1" = -- ] && shift
exec "$@"
F
for c in busctl journalctl ausearch; do
  cat > "$T/bin/$c" <<'F'
#!/bin/sh
echo "$(basename "$0") $*" >> "$LOG"
[ "${NOMATCH:-}" = "$(basename "$0")" ] && { echo "<no matches>"; exit 1; }
echo "out of $(basename "$0")"
[ "${FAIL_CMD:-}" = "$(basename "$0")" ] && exit 3
[ "${RC1_TEXT:-}" = "$(basename "$0")" ] && { echo "other text"; exit 1; }
exit 0
F
done
chmod +x "$T"/bin/*
export LOG=$T/log BUSREAD_TEST=1
run() { PATH=$T/bin:$PATH sh "$S" "$@" > "$T/out" 2>&1; }
: > "$LOG"; run claude2; rc=$?
ok "claude2 runs, rc 0" '[ $rc = 0 ]'
ok "READ OK printed" 'grep -q "^READ OK: 3 sections" "$T/out"'
ok "three reads in order" '[ "$(grep -o "^out of .*" "$T/out" | tr "\n" ,)" = "out of busctl,out of journalctl,out of ausearch," ]'
ok "busctl --user status as account" 'grep -q "^runuser -u claude2 -- env XDG_RUNTIME_DIR=/run/user/1002 busctl --user --no-pager status" "$LOG"'
ok "journal reads dbus-broker, 30 lines" 'grep -q "journalctl --user -u dbus-broker -n 30" "$LOG"'
ok "ausearch avc recent" 'grep -q "^ausearch -m avc -ts recent" "$LOG"'
ok "only three reads logged" '[ "$(grep -vc "^runuser" "$LOG")" = 3 ]'
: > "$LOG"; run claude2; : > "$LOG"; FAIL_CMD=ausearch run claude2; rc=$?
ok "failing read -> rc 1, READ FAILED" '[ $rc = 1 ] && grep -q "^READ FAILED" "$T/out"'
: > "$LOG"; NOMATCH=ausearch run claude2; rc=$?
ok "ausearch <no matches> rc 1 -> rc 0, READ OK" '[ $rc = 0 ] && grep -q "^READ OK" "$T/out"'
: > "$LOG"; RC1_TEXT=ausearch run claude2; rc=$?
ok "ausearch rc 1 other text -> READ FAILED" '[ $rc = 1 ] && grep -q "^READ FAILED" "$T/out"'
: > "$LOG"; NOMATCH=busctl run claude2; rc=$?
ok "busctl rc 1 <no matches> still fails" '[ $rc = 1 ]'
for a in root claude claudeX claude2x "claude2;id" claude100 ""; do
  : > "$LOG"; run "$a"; rc=$?
  ok "refuses account '$a'" '[ $rc = 1 ] && [ ! -s "$LOG" ]'
done
: > "$LOG"; run claude9; rc=$?
ok "refuses unknown claude9" '[ $rc = 1 ] && [ ! -s "$LOG" ]'
: > "$LOG"; run; rc=$?
ok "refuses no argument" '[ $rc = 1 ]'
ln -s "$S" "$T/link.sh"
: > "$LOG"; PATH=$T/bin:$PATH sh "$T/link.sh" claude2 > "$T/out" 2>&1; rc=$?
ok "refuses a symlink" '[ $rc = 1 ] && grep -q symlink "$T/out" && [ ! -s "$LOG" ]'
out=$(env -u BUSREAD_TEST PATH=$T/bin:$PATH sh "$S" claude2 2>&1); rc=$?
ok "refuses non-root without BUSREAD_TEST" '[ $rc = 1 ]'
# steps file
F=$D/wiki/queue/2814.steps
dst=/usr/local/sbin/claude-read-worker-user-bus
pin=$(awk '$1=="gsu-file" {print $4}' "$F")
ok "pin matches script" '[ "$pin" = "$(sha256sum "$S" | cut -d" " -f1)" ]'
ok "installs to $dst" "grep -q '^gsu-file modules/runner/read-worker-user-bus.sh $dst ' '$F'"
ok "run step names one account" "grep -qx '$dst claude2' '$F'"
ok "path is allowlisted" "cat '$D/wiki/queue/allowlist.txt' '$D'/wiki/queue/allowlist.d/*.txt | grep -qxF '$dst'"
out=$(python3 -I "$D/tools/check-steps-pins" --root "$D" "$F" 2>&1); rc=$?
ok "check-steps-pins passes" '[ $rc = 0 ]'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
