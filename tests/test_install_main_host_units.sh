#!/bin/bash
# shellcheck disable=SC2016
# #2146: main-host installer (fake ROOT, fake systemctl).
cd "$(dirname "$0")/.." || exit 1
fails=0
ck() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails + 1)); fi; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
printf '#!/bin/bash\necho "systemctl $*" >> "$FAKE_LOG"\n' > "$T/bin/systemctl"
chmod +x "$T/bin/systemctl"
I=modules/restore/install-main-host-units.sh
D=$T/root/etc/systemd/system/clock.service.d
run() { ROOT=$T/root SYSTEMCTL=$T/bin/systemctl FAKE_LOG=$T/log sh "$I" "$@"; }

: > "$T/log"
run > "$T/out" 2>&1; rc=$?
ck "install: exit 0, ends Done:" "[ $rc = 0 ] && tail -n1 $T/out | grep -q '^Done:'"
ck "drop-in installed, 0644, same bytes" "cmp -s $D/jobs.conf modules/clock/clock.service.d/jobs.conf && [ \$(stat -c %a $D/jobs.conf) = 644 ]"
ck "ship state folder 0700" "[ \$(stat -c %a $T/root/var/lib/clock/ship-backup) = 700 ]"
ck "reload before enable clock.timer" "[ \"\$(cat $T/log)\" = \"\$(printf 'systemctl daemon-reload\nsystemctl enable --now clock.timer')\" ]"
ck "no jobs.env: warning before Done:" "[ \$(grep -n '^jobs.env missing: ship-backup will fail each tick' $T/out | cut -d: -f1) = \$(( \$(wc -l < $T/out) - 1 )) ]"
mkdir -p "$T/root/etc/clock"; : > "$T/root/etc/clock/jobs.env"
run > "$T/out2" 2>&1; ck "jobs.env present: no warning, still installs" "! grep -q 'jobs.env missing' $T/out2 && tail -n1 $T/out2 | grep -q '^Done:'"
cp "$D/jobs.conf" "$T/first"; run >/dev/null 2>&1
ck "idempotent: second run, same file" "cmp -s $T/first $D/jobs.conf"
run --undo > "$T/out" 2>&1; rc=$?
ck "undo removes the drop-in and reloads" "[ $rc = 0 ] && [ ! -e $D/jobs.conf ] && tail -n1 $T/log | grep -q daemon-reload"
run --bad >/dev/null 2>&1; ck "bad flag exit 2" "[ \$? = 2 ]"
sh "$I" >/dev/null 2>&1; ck "not root, no ROOT: refused" "[ \$? = 1 ]"
mkdir -p "$T/repo/modules"; cp -r modules/restore modules/clock modules/hub modules/deadman "$T/repo/modules/"
rm "$T/repo/modules/hub/backup.py"
: > "$T/log"; ROOT=$T/r2 SYSTEMCTL=$T/bin/systemctl FAKE_LOG=$T/log REPO=$T/repo sh "$I" >/dev/null 2> "$T/err"; rc=$?
ck "missing pinned file: exit 1, nothing enabled" "[ $rc = 1 ] && grep -q 'backup.py' $T/err && [ ! -s $T/log ]"
ck "no sudo in the script" "! grep -q sudo $I"
[ "${1:-}" = --no-mut ] && { [ $fails = 0 ]; exit $?; }
mut() { local n=$1; shift; o=$(tools/run-mutation "$@" 2>&1 | head -n 1); echo "mutation $n: $o"; case $o in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac; }
mut "enable dropped" $I 'enable --now clock.timer' 'is-enabled clock.timer' -- bash tests/test_install_main_host_units.sh --no-mut
mut "file check dropped" $I 'modules/hub/backup.py' 'modules/hub/README.md' -- bash tests/test_install_main_host_units.sh --no-mut
mut "undo keeps drop-in" $I 'rm -f "$D/jobs.conf"' ':' -- bash tests/test_install_main_host_units.sh --no-mut
[ $fails = 0 ] && echo "ok: main host units tests" || echo "FAIL: $fails"
exit $((fails > 0))
