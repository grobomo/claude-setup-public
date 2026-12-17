#!/bin/sh
# Tests setup-sudo-no-syslog.sh WITHOUT root: fake root dir plus fake
# sudo/visudo; a real visudo -cf runs too if visudo is installed.
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=$HERE/setup-sudo-no-syslog.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/etc/sudoers.d" "$T/var/log"
F=$T/etc/sudoers.d/claude-setup-no-syslog
# fake sudo -V (with a logfile) and a no-logfile variant
printf '#!/bin/sh\necho "Path to log file: /var/log/sudo.log"\n' > "$T/sudo"
printf '#!/bin/sh\necho "Syslog facility: authpriv"\n' > "$T/sudo-nolog"
# fake visudo: -cf FILE passes unless FILE has "BAD"; -c passes
cat > "$T/visudo" <<'EOS'
#!/bin/sh
[ "$1" = -cf ] && grep -q BAD "$2" && exit 1
exit 0
EOS
chmod +x "$T/sudo" "$T/sudo-nolog" "$T/visudo"
run() { ROOT=$T SUDO=$T/sudo VISUDO=${VISUDO:-$T/visudo} sh "$S" "$@" 2>&1; }

out=$(run check); check "check on empty root: OFF, no change" '[ $? -eq 0 ] && echo "$out" | grep -q "state: OFF" && [ ! -e "$F" ]'
out=$(sh "$S" check 2>&1); check "no ROOT and not root: refused" '[ $? -ne 0 ]'
out=$(run apply); rc=$?
check "apply: file mode 440" '[ $rc -eq 0 ] && [ "$(stat -c %a "$F")" = 440 ]'
check "apply: default workers, one rule line" '[ "$(grep -v "^#" "$F")" = "Defaults>claude2,claude3,claude4,claude5 !syslog" ]'
check "apply: no temp files left" '[ "$(ls -A "$T/etc/sudoers.d")" = claude-setup-no-syslog ]'
out=$(run check); check "check: shows ON and the rule" 'echo "$out" | grep -q "state: ON" && echo "$out" | grep -q "!syslog"'
out=$(run apply); check "apply twice: ok" '[ $? -eq 0 ]'
out=$(run undo); check "undo: file gone" '[ $? -eq 0 ] && [ ! -e "$F" ]'
out=$(run undo); check "undo twice: ok" '[ $? -eq 0 ]'
out=$(run apply 'a;b'); check "bad user name refused" '[ $? -ne 0 ] && [ ! -e "$F" ]'
out=$(run apply 'x y'); check "space in user refused" '[ $? -ne 0 ] && [ ! -e "$F" ]'
out=$(run apply bad); check "custom user list" '[ $? -eq 0 ] && grep -qx "Defaults>bad !syslog" "$F"'
run undo > /dev/null
out=$(run apply claude2 claude); check "claude (gsu window account) refused" '[ $? -ne 0 ] && [ ! -e "$F" ]'
out=$(run apply root); check "root refused" '[ $? -ne 0 ] && [ ! -e "$F" ]'
printf 'USER=winacct\n' > "$T/etc/claude-sudo-window.conf"
out=$(run apply winacct); check "account in window conf refused" '[ $? -ne 0 ] && [ ! -e "$F" ]'
out=$(run apply claude2); check "worker still ok with conf" '[ $? -eq 0 ]'
check "no ':' rule ever written" '! grep -q "^Defaults:" "$F"'
run undo > /dev/null; rm -f "$T/etc/claude-sudo-window.conf"
out=$(run apply BAD); check "uppercase user refused" '[ $? -ne 0 ]'
# visudo rejects: nothing moves into place
printf '#!/bin/sh\n[ "$1" = -cf ] && exit 1\nexit 0\n' > "$T/visudo-fail"; chmod +x "$T/visudo-fail"
out=$(VISUDO=$T/visudo-fail run apply); check "visudo -cf fails: not installed, no temp" '[ $? -ne 0 ] && [ -z "$(ls -A "$T/etc/sudoers.d")" ]'
# no logfile: refuse
out=$(ROOT=$T SUDO=$T/sudo-nolog VISUDO=$T/visudo sh "$S" apply 2>&1); check "no sudo logfile: refused" '[ $? -ne 0 ] && [ ! -e "$F" ]'
# foreign file is not removed by undo
echo "Defaults foo" > "$F"
out=$(run undo); check "undo leaves a foreign file" '[ $? -ne 0 ] && [ -f "$F" ]'
rm -f "$F"
# symlink refused
ln -s /etc/passwd "$F"
out=$(run apply); check "symlink target refused" '[ $? -ne 0 ] && [ -L "$F" ]'
rm -f "$F"
# real visudo on the generated text. Skip if missing, and skip the
# Rust rewrite (visudo-rs, default on new Ubuntu): it has no syslog
# setting (cannot be turned off there) and rejects the line. The
# script targets classic sudo ("visudo version ..."), as on AlmaLinux (#903).
if ! command -v visudo > /dev/null; then echo "SKIP  real visudo not installed"
elif vv=$(visudo --version 2>&1 | head -n 1); ! echo "$vv" | grep -q '^visudo version'; then
  echo "SKIP  visudo --version: $vv | reason: not classic sudo (visudo-rs has no syslog setting)"
else
  run apply > /dev/null
  out=$(visudo -cf "$F" 2>&1); check "real visudo -cf accepts the file" '[ $? -eq 0 ]'
  run undo > /dev/null
fi
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
