#!/bin/bash
# #2093: VPS user units + installer (fake HOME, fake systemctl/loginctl) and the
# preflight-failure alert route (OnFailure -> alert-preflight-failed -> file channel).
cd "$(dirname "$0")/.." || exit 1
R=$PWD; fails=0
ck() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails + 1)); fi; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home"
cat > "$T/bin/systemctl" <<'F'
#!/bin/bash
echo "systemctl $*" >> "$FAKE_LOG"
F
cat > "$T/bin/loginctl" <<'F'
#!/bin/bash
echo "loginctl $*" >> "$FAKE_LOG"
echo "${FAKE_LINGER:-yes}"
F
chmod +x "$T/bin/"*
run() { HOME=$T/home PATH=$T/bin:$PATH FAKE_LOG=$T/log "$@"; }
I=modules/restore/install-vps-user-units.sh
D=$T/home/.config/systemd/user

: > "$T/log"
run env FAKE_LINGER=no bash $I > "$T/out" 2> "$T/err"; rc=$?
ck "linger off: exit 1" "[ $rc = 1 ]"
ck "linger off: prints the root line" "grep -q 'loginctl enable-linger' $T/err"
ck "linger off: nothing installed or enabled" "[ ! -d $D ] && ! grep -q '^systemctl' $T/log"

: > "$T/log"
run bash $I > "$T/out" 2>&1; rc=$?
ck "install: exit 0" "[ $rc = 0 ]"
for f in deadman-check.service deadman-check.timer restore-preflight.service restore-preflight.timer restore-preflight-failed.service; do
  ck "installed $f" "[ -f $D/$f ]"
done
ck "daemon-reload, then both timers enabled" "grep -q 'systemctl --user daemon-reload' $T/log && grep -q 'enable --now deadman-check.timer' $T/log && grep -q 'enable --now restore-preflight.timer' $T/log"
ck "no root commands (no sudo, no system-wide systemctl)" "! grep -q sudo $R/$I && ! grep '^systemctl' $T/log | grep -vq -- '--user'"
cp -r "$D" "$T/first"; run bash $I >/dev/null 2>&1
ck "idempotent: second run, same files" "diff -r $T/first $D >/dev/null"
run bash $I --undo >/dev/null 2>&1
ck "undo removes the units" "[ -z \"\$(ls $D)\" ]"
run bash $I --bad >/dev/null 2>&1; ck "bad flag exit 2" "[ \$? = 2 ]"

U=modules/restore/units
ck "deadman unit runs deadman-check from the clone" "grep -q 'ExecStart=.*%h/claude-setup/modules/deadman/deadman-check' $U/deadman-check.service"
ck "preflight unit runs restore-hub --preflight" "grep -q 'ExecStart=.*restore-hub --preflight' $U/restore-preflight.service"
ck "env files are optional (-)" "grep -q '^EnvironmentFile=-%h/.config/' $U/deadman-check.service $U/restore-preflight.service"
ck "preflight failure routes to the alert unit" "grep -q '^OnFailure=restore-preflight-failed.service' $U/restore-preflight.service && grep -q 'alert-preflight-failed' $U/restore-preflight-failed.service"
ck "deadman timer is 1 min, preflight daily" "grep -q 'OnUnitActiveSec=1min' $U/deadman-check.timer && grep -q 'OnCalendar=daily' $U/restore-preflight.timer"

# alert route: a failing preflight (bad backup dir) -> the alert reaches the file channel
A=$T/alerts; mkdir -p "$A"
HOME=$T/home RESTORE_BACKUPS=$T/none python3 -I modules/restore/restore-hub --preflight >/dev/null 2>&1; rc=$?
ck "preflight fails when there is no backup (rc != 0)" "[ $rc != 0 ]"
DEADMAN_CHANNELS=file:$A python3 -I modules/restore/alert-preflight-failed 2>"$T/e"; rc=$?
ck "alert script exit 0 with a file channel" "[ $rc = 0 ]"
ck "alert file written and names the preflight" "grep -rlq 'PREFLIGHT FAILED' $A"
touch "$T/afile"
DEADMAN_CHANNELS=file:$T/afile/sub python3 -I modules/restore/alert-preflight-failed 2>"$T/e"; rc=$?
ck "a failing channel: exit 1, named on stderr" "[ $rc = 1 ] && grep -q failed $T/e"
DEADMAN_CHANNELS="" python3 -I modules/restore/alert-preflight-failed 2>"$T/e"; rc=$?
ck "no channel configured: exit 1, says so" "[ $rc = 1 ] && grep -q 'nobody was told' $T/e"

if command -v systemd-analyze >/dev/null; then
  X=$(mktemp -d); trap 'rm -rf "$T" "$X"' EXIT
  for f in $U/*.service $U/*.timer; do
    o=$(XDG_RUNTIME_DIR=$X systemd-analyze --user verify "$f" 2>&1 | grep -v 'not found\|No such file' )
    ck "verify $(basename $f)" "[ -z \"\$o\" ]"
  done
  rm -rf "$X"
fi
[ "${1:-}" = --no-mut ] && { [ $fails = 0 ]; exit $?; }
mut() { local n=$1; shift; o=$(tools/run-mutation "$@" 2>&1 | head -n 1); echo "mutation $n: $o"; case $o in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac; }
mut "linger check dropped" $I '!= yes ]; then' '!= nope ]; then' -- bash tests/test_vps_user_units_2093.sh --no-mut
mut "OnFailure dropped" $U/restore-preflight.service 'OnFailure=' 'XOnFailure=' -- bash tests/test_vps_user_units_2093.sh --no-mut
mut "alert swallows channel errors" modules/restore/alert-preflight-failed 'return 1 if bad else 0' 'return 0' -- bash tests/test_vps_user_units_2093.sh --no-mut
[ $fails = 0 ] && echo "ok: vps user units tests" || echo "FAIL: $fails"
exit $((fails > 0))
