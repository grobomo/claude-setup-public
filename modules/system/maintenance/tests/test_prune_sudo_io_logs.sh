#!/bin/sh
# Tests prune-sudo-io-logs.sh (#754) with a fake sudo-io tree under
# ROOT and a fake systemctl. Safe anywhere: no root, changes nothing
# outside a temp dir. Usage: sh tests/test_prune_sudo_io_logs.sh
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
[ "$(id -u)" != 0 ] || { echo "FATAL: run as a normal user (root ignores the test hooks)"; exit 1; }
S=$(cd "$(dirname "$0")/.." && pwd)/prune-sudo-io-logs.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export ROOT="$T/root" SYSTEMCTL="$T/systemctl"
cat > "$SYSTEMCTL" <<EOS
#!/bin/sh
echo "\$*" >> "$T/sc"
case \$1 in is-active)
  if [ -f "$T/active-\$2" ]; then echo active; else echo inactive; exit 3; fi ;;
esac
EOS
chmod +x "$SYSTEMCTL"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
D=$ROOT/var/log/sudo-io
OLD=$(date -d '100 days ago' +%Y%m%d%H%M)
sess() { # sess PATH old|new: a session dir with timing + ttyout
  mkdir -p "$D/$1"; echo data > "$D/$1/ttyout"; echo t > "$D/$1/timing"
  [ "$2" = new ] || touch -t "$OLD" "$D/$1/timing"
}
reset() {
  rm -rf "$ROOT" "$T/out1" "$T/out2" "$T/out3" "$T/sc"; mkdir -p "$ROOT/etc/sudoers.d"
  echo 'Defaults>claude2 log_output, log_subcmds' > "$ROOT/etc/sudoers"
  sess 00/00/01 old; sess 00/00/02 old; sess 00/01/01 new
  sess 00/02/01 old                      # its parents empty after
  echo 2 > "$D/seq"
  # symlinks: a whole "session" that points outside, and a link
  # inside an old session; neither target may be touched
  mkdir -p "$T/out1" "$T/out2"; echo t > "$T/out1/timing"
  touch -t "$OLD" "$T/out1/timing"; echo keep > "$T/out2/keep"
  ln -s "$T/out1" "$D/00/00/03"; ln -s "$T/out2" "$D/00/00/01/link"
  # a link in a NEW session to a dir holding an old "session":
  # following links (find -L) would delete outside data
  mkdir -p "$T/out3/sub"; echo t > "$T/out3/sub/timing"
  touch -t "$OLD" "$T/out3/sub/timing"; ln -s "$T/out3" "$D/00/01/01/link"
}

# --- dry run lists, deletes nothing ---
reset
out=$(sh "$S" run --days 90 --dry-run 2>&1); rc=$?
check "dry-run exit 0" '[ $rc = 0 ]'
check "dry-run lists the 3 old dirs" '[ "$(echo "$out" | grep -c "^[0-9]*K /var/log/sudo-io/00/0[02]/0[12]$")" = 3 ]'
check "dry-run says would delete 3" 'echo "$out" | grep -q "^would delete 3 session dirs older than 90 days"'
check "dry-run kept every dir" '[ -d "$D/00/00/01" ] && [ -d "$D/00/00/02" ] && [ -d "$D/00/02/01" ]'

# --- real run ---
out=$(sh "$S" run --days 90 2>&1); rc=$?
check "run exit 0" '[ $rc = 0 ]'
check "run says deleted 3" 'echo "$out" | grep -q "^deleted 3 session dirs"'
check "old sessions gone" '[ ! -e "$D/00/00/01" ] && [ ! -e "$D/00/00/02" ] && [ ! -e "$D/00/02/01" ]'
check "emptied parent removed" '[ ! -e "$D/00/02" ]'
check "new session kept" '[ -f "$D/00/01/01/ttyout" ]'
check "seq file and shared parent kept" '[ -f "$D/seq" ] && [ -d "$D/00/00" ]'
check "symlinked session kept (not followed)" '[ -L "$D/00/00/03" ] && [ -f "$T/out1/timing" ]'
check "link target inside old session kept" '[ -f "$T/out2/keep" ]'
check "old dir behind a link not deleted" '[ -f "$T/out3/sub/timing" ]'
out=$(sh "$S" run --days 90 2>&1)
check "second run deletes nothing" 'echo "$out" | grep -q "^deleted 0 session dirs"'

# --- edges: a newer timing keeps it; days bounds ---
reset
out=$(sh "$S" run --days 120 2>&1)
check "--days 120 keeps 100-day-old" 'echo "$out" | grep -q "^deleted 0 " && [ -d "$D/00/00/01" ]'
for a in "" "--days 5" "--days abc" "--days 9999" "--days"; do
  # shellcheck disable=SC2086
  out=$(sh "$S" run $a 2>&1); rc=$?
  check "refuses run '$a'" '[ $rc != 0 ] && [ -d "$D/00/00/01" ]'
done
out=$(sh "$S" bogus 2>&1); rc=$?
check "unknown command fails" '[ $rc != 0 ]'
out=$(ROOT='' sh "$S" run --days 90 2>&1); rc=$?
check "non-root without ROOT refuses" '[ $rc != 0 ] && echo "$out" | grep -q "run as root"'

# --- iolog_dir from sudoers ---
reset
mkdir -p "$ROOT/srv/io/0a"; mv "$D/00/00/01" "$ROOT/srv/io/0a/"
echo 'Defaults iolog_dir="/srv/io"' > "$ROOT/etc/sudoers.d/io"
out=$(sh "$S" run --days 90 2>&1)
check "uses iolog_dir from sudoers.d" '[ ! -e "$ROOT/srv/io/0a" ] && [ -d "$D/00/00/02" ]'
echo 'Defaults iolog_dir=/var/log/sudo-io/%{user}' > "$ROOT/etc/sudoers.d/io"
out=$(sh "$S" run --days 90 2>&1); rc=$?
check "refuses iolog_dir with % escapes" '[ $rc != 0 ] && [ -d "$D/00/00/02" ]'
printf 'Defaults iolog_dir=/a\nDefaults iolog_dir=/b\n' > "$ROOT/etc/sudoers.d/io"
out=$(sh "$S" run --days 90 2>&1); rc=$?
check "refuses iolog_dir set twice" '[ $rc != 0 ]'
rm "$ROOT/etc/sudoers.d/io"

# --- log dir is a symlink / missing ---
reset
mv "$D" "$T/real-io"; ln -s "$T/real-io" "$D"
out=$(sh "$S" run --days 90 2>&1); rc=$?
check "refuses a symlinked log dir" '[ $rc != 0 ] && [ -d "$T/real-io/00/00/01" ]'
rm "$D"; rm -rf "$T/real-io"
out=$(sh "$S" run --days 90 2>&1); rc=$?
check "missing log dir is ok" '[ $rc = 0 ] && echo "$out" | grep -q missing'

# --- install / check / rollback ---
reset
U=$ROOT/etc/systemd/system/claude-prune-sudo-io-logs
touch "$T/active-claude-prune-sudo-io-logs.timer" "$T/active-systemd-tmpfiles-clean.timer"
out=$(sh "$S" install --days 90 2>&1); rc=$?
check "install exit 0" '[ $rc = 0 ] && echo "$out" | grep -q "check ok"'
check "service runs with the days" 'grep -qx "ExecStart=/usr/local/sbin/claude-prune-sudo-io-logs run --days 90" "$U.service"'
check "timer daily, persistent" 'grep -qx OnCalendar=daily "$U.timer" && grep -qx Persistent=true "$U.timer"'
check "timer enabled and started" 'grep -qx "enable --now claude-prune-sudo-io-logs.timer" "$T/sc"'
out=$(sh "$S" install 2>&1); rc=$?
check "install needs --days" '[ $rc != 0 ]'
rm "$T/active-systemd-tmpfiles-clean.timer"
out=$(sh "$S" check 2>&1); rc=$?
check "check fails when tmpfiles-clean inactive" '[ $rc != 0 ] && echo "$out" | grep -q "systemd-tmpfiles-clean.timer: inactive"'
echo "# not ours" > "$ROOT/etc/systemd/system/other.timer"
out=$(sh "$S" rollback 2>&1); rc=$?
check "rollback removes both units" '[ $rc = 0 ] && [ ! -e "$U.service" ] && [ ! -e "$U.timer" ]'
check "rollback disables the timer" 'grep -qx "disable --now claude-prune-sudo-io-logs.timer" "$T/sc"'
check "rollback leaves other units" '[ -f "$ROOT/etc/systemd/system/other.timer" ]'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
