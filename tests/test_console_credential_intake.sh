#!/bin/bash
# Tests for modules/console-runner/credential_intake.py (#1305).
# No root: --owner none, local timer, temp dir.
S=$(dirname "$0")/../modules/console-runner/credential_intake.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
L=$T/log; F=$T/cred; SEC=hunter2-SECRET-xyz
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
I() { python3 -I "$S" intake --owner none --timer local \
  --log-file "$L" "$@"; }

echo $SEC | I --path $F --ttl 600
[ "$(stat -c %a $F)" = 600 ] && ok mode0600 || bad mode
[ "$(cat $F)" = $SEC ] && ok content || bad content

echo x | I --path $F --ttl 600 2>/dev/null \
  && bad exists-allowed || ok exists-refused
[ "$(cat $F)" = $SEC ] && ok untouched || bad overwritten

python3 -I "$S" delete --path $F --log-file "$L" --why stop
[ ! -e $F ] && ok stop-delete || bad stop-delete

ln -s $T/target $T/link
echo x | I --path $T/link --ttl 600 2>/dev/null \
  && bad symlink-allowed || ok symlink-refused
[ ! -e $T/target ] && ok no-target-created || bad target-created
mkdir $T/real; ln -s $T/real $T/dlink
echo x | I --path $T/dlink/c --ttl 600 2>/dev/null \
  && bad dirlink-allowed || ok dirlink-refused

echo $SEC | I --path $F --ttl 2
sleep 4
[ ! -e $F ] && ok timed-delete || bad timed-delete

echo $SEC | I --path $F --ttl 3
sleep 0.3
ps -eo args | grep -F -- "$SEC" | grep -v grep >/dev/null \
  && bad value-in-ps || ok value-not-in-ps
grep -rqF "$SEC" "$L" && bad value-in-log || ok value-not-in-log
grep -q 'console-runner credential file deleted' "$L" \
  && ok log-line || bad log-line
sleep 4

# failure after the file is created must remove it
mkdir $T/bin; printf '#!/bin/sh\nexit 1\n' >$T/bin/systemd-run
chmod +x $T/bin/systemd-run
echo $SEC | PATH=$T/bin:$PATH python3 -I "$S" intake \
  --owner none --timer systemd --path $F 2>/dev/null \
  && bad sched-fail-exit0 || ok sched-fail-nonzero
[ ! -e $F ] && ok sched-fail-removed || bad sched-fail-kept
echo $SEC | python3 -I "$S" intake --owner no-such-user-x \
  --timer local --path $F 2>/dev/null \
  && bad owner-fail-exit0 || ok owner-fail-nonzero
[ ! -e $F ] && ok owner-fail-removed || bad owner-fail-kept

# #1199 plan phase 4: with no --ttl the systemd timer fires at 2 h (7200 s)
# and its command line names the delete job, never the value.
printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"%s/sdargs"\n' "$T" >$T/bin/systemd-run
echo $SEC | PATH=$T/bin:$PATH python3 -I "$S" intake \
  --owner none --timer systemd --path $F --log-file "$L"
grep -qx -- '--on-active=7200s' $T/sdargs && ok default-ttl-2h || bad default-ttl-2h
grep -qx delete $T/sdargs && ok timer-runs-delete || bad timer-runs-delete
grep -qF -- "$SEC" $T/sdargs && bad value-in-timer-args || ok value-not-in-timer-args
grep -q 'deletes in 7200s' "$L" && ok log-says-7200 || bad log-says-7200
rm -f $F

# --ttl outside 1..7200 is refused, nothing written (#3790)
for t in 7201 0 -5; do
  e=$(echo x | I --path $F --ttl=$t 2>&1 >/dev/null); rc=$?
  [ $rc -ne 0 ] && ok ttl-$t-nonzero || bad ttl-$t-nonzero
  case $e in refused:*) ok ttl-$t-refused;; *) bad ttl-$t-refused;; esac
  [ ! -e $F ] && ok ttl-$t-nofile || bad ttl-$t-nofile
done
# a directory that group or others can write is refused, nothing written (#1199)
for m in 770 707 777 1777; do
  mkdir $T/d$m; chmod $m $T/d$m
  echo x | I --path $T/d$m/c --ttl 600 2>/dev/null \
    && bad dir$m-allowed || ok dir$m-refused
  [ ! -e $T/d$m/c ] && ok dir$m-nofile || bad dir$m-file
done
mkdir $T/d700; chmod 700 $T/d700
echo x | I --path $T/d700/c --ttl 600 && ok dir700-allowed || bad dir700-allowed
rm -f $T/d700/c
# the real tmpfs (#1199): /dev/shm itself is 1777 and is refused; the howto's
# own 0700 subdirectory made under umask 002 is accepted
if [ -d /dev/shm ] && [ -w /dev/shm ]; then
  echo x | I --path /dev/shm/cred-$$ --ttl 600 2>/dev/null \
    && { bad devshm-allowed; rm -f /dev/shm/cred-$$; } || ok devshm-refused
  RD=/dev/shm/console-cred-test-$$
  (umask 002; mkdir -m 700 "$RD")
  echo x | I --path "$RD/cred" --ttl 600 \
    && [ "$(stat -c %a "$RD/cred")" = 600 ] && ok devshm-subdir-allowed || bad devshm-subdir-allowed
  rm -rf "$RD"
else
  ok devshm-skipped
fi
echo $SEC | I --path $F --ttl 7200
[ "$(stat -c %a $F)" = 600 ] && ok ttl-7200-writes || bad ttl-7200-writes
python3 -I "$S" delete --path $F --log-file "$L" --why stop
# DEFAULT_TTL must match the consent profiles' time box
D=$(python3 -I -c "import sys;sys.path.insert(0,sys.argv[1]);import credential_intake as c;print(c.DEFAULT_TTL)" "$(dirname "$S")")
for j in $(dirname "$0")/../wiki/legal/consent-profiles/*.json; do
  m=$(python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))['time_box_minutes'])" $j)
  n=$(basename "$j")
  [ $((m*60)) = "$D" ] && ok "ttl-matches-$n" || bad "ttl-matches-$n"
done
# an empty credential is refused and leaves no file
: > $T/empty.in
python3 -I "$S" intake --owner none --timer local --path $T/e --log-file "$L" \
  < $T/empty.in 2>/dev/null \
  && bad empty-allowed || ok empty-refused
[ ! -e $T/e ] && ok empty-no-file || bad empty-file-made

# delete never follows a symlink and never removes a non-regular file
echo keep > $T/tgt; ln -s $T/tgt $T/dl
python3 -I "$S" delete --path $T/dl --log-file "$L"
[ -L $T/dl ] && [ "$(cat $T/tgt)" = keep ] && ok delete-symlink-kept || bad delete-symlink
mkdir $T/dd
python3 -I "$S" delete --path $T/dd --log-file "$L"
[ -d $T/dd ] && ok delete-dir-kept || bad delete-dir
grep -q "delete refused: not a regular file" "$L" && ok refused-logged || bad refused-logged

exit $fail
