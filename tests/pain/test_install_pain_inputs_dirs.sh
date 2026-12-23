#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #2331: install-pain-inputs-dirs.sh writes the sysusers and tmpfiles
# confs of decision 0187, runs both tools on them, is idempotent,
# refuses symlinks and fails on a wrong stat. Stub binaries, no root.
set -u
D=$(cd "$(dirname "$0")/../.." && pwd)
S=${S:-$D/modules/pain/install-pain-inputs-dirs.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
mkdir -p "$T/su" "$T/tf" "$T/bin" "$T/run"
printf '#!/bin/sh\n[ "$2" = alice ]\n' > "$T/bin/getent"
printf '#!/bin/sh\necho "sysusers $*" >> %s/calls\n' "$T" > "$T/bin/sysusers"
printf '#!/bin/sh\necho "tmpfiles $*" >> %s/calls\n' "$T" > "$T/bin/tmpfiles"
printf '#!/bin/sh\ncat %s/statout\n' "$T" > "$T/bin/stat"
chmod +x "$T"/bin/*
echo "alice:pain-inputs 2750" > "$T/statout"
mkdir -p "$T/run/p/outbox"
export SYSUSERS_D=$T/su TMPFILES_D=$T/tf GETENT=$T/bin/getent
export SYSTEMD_SYSUSERS=$T/bin/sysusers SYSTEMD_TMPFILES=$T/bin/tmpfiles
export STAT=$T/bin/stat PAIN_INPUTS_DIR=$T/run/p
out=$("$S" alice 2>&1); rc=$?
ok "first run ok (rc $rc)" '[ $rc = 0 ]' || echo "$out"
ok "sysusers conf exact" '[ "$(cat "$T/su/pain-inputs.conf")" = "g pain-inputs -" ]'
want='d /run/pain-inputs 2750 alice pain-inputs -
d /run/pain-inputs/outbox 2750 alice pain-inputs -'
ok "tmpfiles conf exact" '[ "$(cat "$T/tf/pain-inputs.conf")" = "$want" ]'
ok "sysusers ran on the file" 'grep -qx "sysusers $T/su/pain-inputs.conf" "$T/calls"'
ok "tmpfiles --create ran on the file" 'grep -qx "tmpfiles --create $T/tf/pain-inputs.conf" "$T/calls"'
ok "stat output printed" 'printf "%s" "$out" | grep -q "outbox alice:pain-inputs 2750"'
m1=$(stat -c %Y.%i "$T/su/pain-inputs.conf" "$T/tf/pain-inputs.conf")
sleep 1
out=$("$S" alice 2>&1); rc=$?
m2=$(stat -c %Y.%i "$T/su/pain-inputs.conf" "$T/tf/pain-inputs.conf")
ok "second run writes nothing" '[ $rc = 0 ] && [ "$m1" = "$m2" ] && [ "$(printf "%s" "$out" | grep -c unchanged)" = 2 ]'
out=$("$S" bob 2>&1); ok "unknown user refused" '[ $? != 0 ]'
out=$("$S" 'a b' 2>&1); ok "bad name refused" '[ $? != 0 ]'
echo "alice:alice 755" > "$T/statout"
out=$("$S" alice 2>&1); ok "wrong stat exits non-zero" '[ $? != 0 ]'
echo "alice:pain-inputs 2750" > "$T/statout"
rm "$T/tf/pain-inputs.conf"; ln -s "$T/target" "$T/tf/pain-inputs.conf"
out=$("$S" alice 2>&1); rc=$?
ok "symlinked conf refused" '[ $rc != 0 ] && [ ! -e "$T/target" ]'
rm "$T/tf/pain-inputs.conf"
mv "$T/run/p/outbox" "$T/ob"; ln -s "$T/ob" "$T/run/p/outbox"
out=$("$S" alice 2>&1); ok "symlinked dir refused" '[ $? != 0 ]'
# #2482: conf dirs that do not exist yet are made, both files written.
mv "$T/ob" "$T/ob2"; rm "$T/run/p/outbox"; mkdir "$T/run/p/outbox"
export SYSUSERS_D=$T/new/su TMPFILES_D=$T/new/tf
out=$("$S" alice 2>&1); rc=$?
ok "missing conf dirs made (rc $rc)" '[ $rc = 0 ] && [ -f "$T/new/su/pain-inputs.conf" ] && [ -f "$T/new/tf/pain-inputs.conf" ]' || echo "$out"
ok "made dir is 0755" '[ "$(stat -c %a "$T/new/su")" = 755 ]'
mkdir "$T/real"; ln -s "$T/real" "$T/lnk"; export SYSUSERS_D=$T/lnk
out=$("$S" alice 2>&1); ok "symlinked conf dir refused" '[ $? != 0 ] && [ ! -e "$T/real/pain-inputs.conf" ]'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
