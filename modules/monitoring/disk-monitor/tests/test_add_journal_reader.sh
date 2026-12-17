#!/usr/bin/env bash
# Tests for add-journal-reader.sh (#1101). No real root: re-runs itself
# in a user namespace where it is "root", with a private /etc copy.
# usermod/gpasswd are stubs that edit the private /etc/group (the real
# ones need /etc/shadow); "id -nG" reads it for real.
# Usage: bash tests/test_add_journal_reader.sh [SCRIPT_TO_TEST]
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=$(realpath "${1:-$HERE/add-journal-reader.sh}")
if [ -z "${AJR_INNER:-}" ] && ! unshare -Urm true 2>/dev/null; then
  echo "SKIP: no user namespaces here"; exit 0
fi
if [ -z "${AJR_INNER:-}" ]; then
  exec env AJR_INNER=1 unshare -Urm bash "$0" "$SRC"
fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/etc" "$T/bin"
cp --no-preserve=ownership /etc/nsswitch.conf "$T/etc/" 2>/dev/null
mount --bind "$T/etc" /etc
printf '%s\n' root:x:0:0::/root:/bin/sh tman:x:1001:1001::/x:/bin/sh \
  > /etc/passwd
printf '%s\n' root:x:0: tman:x:1001: systemd-journal:x:190: > /etc/group
cat > "$T/bin/usermod" <<'S'
#!/bin/sh
echo "usermod $*" >> "$CALLS"
sed -i "s/^$2:\(.*\):\$/$2:\1:$3/" /etc/group
S
cat > "$T/bin/gpasswd" <<'S'
#!/bin/sh
echo "gpasswd $*" >> "$CALLS"
sed -i "s/^$3:\(.*\):$2\$/$3:\1:/" /etc/group
S
chmod +x "$T/bin"/*
export PATH=$T/bin:$PATH CALLS=$T/calls
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
C=/etc/claude-sudo-window.conf
conf() { printf '%s\n' "$@" > $C; chmod 644 $C; }
run() { sh "$SRC" "$@" 2>&1; }
inj() { grep -q '^systemd-journal:.*:tman$' /etc/group; }

conf USER=thuman PLANUSER=tman; : > "$CALLS"
out=$(run); rc=$?
check "1 adds the account" '[ $rc -eq 0 ] && inj && [[ "$out" == "ok: tman in systemd-journal" ]]'
out=$(run); rc=$?
check "2 second run: ok, no usermod" '[ $rc -eq 0 ] && [ "$(grep -c usermod "$CALLS")" = 1 ]'
out=$(run --undo); rc=$?
check "3 --undo removes it" '[ $rc -eq 0 ] && ! inj && [[ "$out" == "ok: tman not in systemd-journal" ]]'
out=$(run --undo); rc=$?
check "4 --undo again: ok, no gpasswd" '[ $rc -eq 0 ] && [ "$(grep -c gpasswd "$CALLS")" = 1 ]'
conf PLANUSER=root; : > "$CALLS"; out=$(run); rc=$?
check "5 refuses root" '[ $rc -ne 0 ] && [[ "$out" == *"refusing root"* ]] && [ ! -s "$CALLS" ]'
conf PLANUSER=nobody9; out=$(run); rc=$?
check "6 refuses unknown user" '[ $rc -ne 0 ] && [[ "$out" == *"unknown user"* ]] && [ ! -s "$CALLS" ]'
conf USER=thuman; out=$(run); rc=$?
check "7 no PLANUSER: refuses" '[ $rc -ne 0 ] && [[ "$out" == *"no valid PLANUSER"* ]]'
conf 'PLANUSER=tman;id'; out=$(run); rc=$?
check "8 odd name: refuses" '[ $rc -ne 0 ] && [ ! -s "$CALLS" ]'
conf PLANUSER=tman; chmod 666 $C; out=$(run); rc=$?
check "9 writable config: refuses" '[ $rc -ne 0 ] && [[ "$out" == *"writable"* ]]'
conf PLANUSER=tman; out=$(run tman); rc=$?
check "10 free-form argument: refused" '[ $rc -ne 0 ] && [ ! -s "$CALLS" ]'
rm $C; out=$(run); rc=$?
check "11 no gsu conf: refuses" '[ $rc -ne 0 ] && [[ "$out" == *"gsu not installed"* ]]'
echo "---"; echo "passed $pass, failed $fail"; [ "$fail" -eq 0 ]
