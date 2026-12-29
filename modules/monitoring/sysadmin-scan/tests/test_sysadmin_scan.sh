#!/bin/bash
# shellcheck disable=SC2015,SC2016,SC2086
# Test the sysadmin scan (#3972): each check gives one finding naming the host
# for a bad fixture and none for a clean one; no repeat card; a broken check
# does not stop the others; the runner has the job line.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export SCAN_HOST=fakehost
# fixtures: one dir per case
mkdir -p "$T/badhome/.ssh" "$T/goodhome/.ssh" "$T/ww" "$T/log"
chmod 775 "$T/badhome"; chmod 755 "$T/goodhome"; chmod 700 "$T/badhome/.ssh"; mkdir -p "$T/badssh/.ssh"; chmod 755 "$T/badssh" "$T/badssh/.ssh"; chmod 700 "$T/goodhome/.ssh"
touch "$T/ww/f"; chmod 666 "$T/ww/f"; mkdir "$T/cleanww"; touch "$T/cleanww/f"
printf 'passwordauthentication yes\nkbdinteractiveauthentication no\npermitrootlogin no\npubkeyauthentication yes\nx11forwarding no\n' >"$T/sshd-bad"
printf 'passwordauthentication no\nkbdinteractiveauthentication no\npermitrootlogin no\npubkeyauthentication yes\nx11forwarding no\n' >"$T/sshd-ok"
truncate -s 2M "$T/log/big.log"
mkdir "$T/log2"; truncate -s 2M "$T/log2/big.log"; touch "$T/log2/big.log-1"
# name | bad env | clean env
cases=(
 "world-writable|SCAN_WW_DIRS=$T/ww|SCAN_WW_DIRS=$T/cleanww"
 "home-modes|SCAN_HOME=$T/badhome|SCAN_HOME=$T/goodhome"
 "sshd-settings|SCAN_SSHD_T_CMD='cat $T/sshd-bad'|SCAN_SSHD_T_CMD='cat $T/sshd-ok'"
 "logrotate|SCAN_LOGROTATE_CMD='echo error:\ bad\ stanza'|SCAN_LOGROTATE_CMD='echo reading\ config'"
 "unrotated-logs|SCAN_LOG_DIR=$T/log SCAN_LOG_MAX_MB=1|SCAN_LOG_DIR=$T/log2 SCAN_LOG_MAX_MB=1"
 "journald-size|SCAN_JOURNAL_CMD='echo Archived\ and\ active\ journals\ take\ up\ 3.0G\ in\ the\ file\ system.'|SCAN_JOURNAL_CMD='echo take\ up\ 100.0M\ in\ the\ file\ system.'"
 "failed-units|SCAN_FAILED_CMD='echo foo.service\ loaded\ failed'|SCAN_FAILED_CMD=true"
 "time-sync|SCAN_TIME_CMD='echo no'|SCAN_TIME_CMD='echo yes'"
 "selinux-mode|SCAN_SELINUX_CMD='echo Permissive'|SCAN_SELINUX_CMD='echo Enforcing'"
 "security-updates|SCAN_UPDATES_CMD='echo FEDORA-1\ Moderate/Sec.\ bash-5'|SCAN_UPDATES_CMD=true"
)
for c in "${cases[@]}"; do
  IFS='|' read -r n bad good <<<"$c"
  b=$(eval "env $bad bash $D/check-$n.sh" 2>/dev/null); g=$(eval "env $good bash $D/check-$n.sh" 2>/dev/null)
  if [ "$(echo "$b" | grep -c "^fakehost: $n: ")" = 1 ]; then ok "$n bad fixture: one finding naming host"; else no "$n bad fixture ($b)"; fi
  [ -z "$g" ] && ok "$n clean fixture: none" || no "$n clean fixture gave: $g"
done
# .ssh finding alone (home 755 is fine)
[ "$(SCAN_HOME=$T/badssh bash $D/check-home-modes.sh | grep -c '\.ssh mode 755')" = 1 ] && ok "home-modes: bad .ssh found" || no "bad .ssh"
# sshd -T unreadable: skip, no finding
[ -z "$(SCAN_SSHD_T_CMD=false bash $D/check-sshd-settings.sh 2>/dev/null)" ] && ok "sshd unreadable skips" || no "sshd unreadable skips"
# runner: fake board records adds
cat >"$T/board" <<'EOB'
#!/bin/bash
echo "$*" >>"$BLOG"
EOB
chmod +x "$T/board"; export BLOG=$T/blog
mkdir "$T/chk"; cp "$D/lib.sh" "$T/chk/"
printf '#!/bin/bash\nCHECK=a; . "$(dirname "$0")/lib.sh"; finding x\n' >"$T/chk/check-a.sh"
printf '#!/bin/bash\nexit 3\n' >"$T/chk/check-b.sh"
printf '#!/bin/bash\nCHECK=c; . "$(dirname "$0")/lib.sh"; finding y\n' >"$T/chk/check-c.sh"
run() { SCAN_DIR=$T/chk SCAN_STATE=$T/st SCAN_BOARD=$T/board bash "$D/run-sysadmin-scan.sh" 2>"$T/err"; }
run >/dev/null; rc=$?
[ $rc = 2 ] && ok "broken check: exit 2" || no "broken check exit $rc"
[ "$(wc -l <"$T/blog")" = 2 ] && grep -q "fakehost: a" "$T/blog" && grep -q "fakehost: c" "$T/blog" && ok "broken check did not stop others; 2 cards" || no "cards: $(cat "$T/blog")"
run >/dev/null; [ "$(wc -l <"$T/blog")" = 2 ] && ok "second run: no second card" || no "repeat card"
# a check that carded, then breaks: its key must stay in the state (no duplicate card later)
printf '#!/bin/bash\nCHECK=d; . "$(dirname "$0")/lib.sh"; [ -f "$BREAK" ] && exit 3; finding z\n' >"$T/chk/check-d.sh"
export BREAK=$T/break
run >/dev/null; n=$(wc -l <"$T/blog")
touch "$BREAK"; run >/dev/null; grep -qxF "fakehost: d" "$T/st/carded" && ok "broken check keeps its old key" || no "key forgotten: $(cat "$T/st/carded")"
rm "$BREAK"; run >/dev/null; [ "$(wc -l <"$T/blog")" = "$n" ] && ok "check back after a break: no duplicate card" || no "duplicate card"
rm "$T/chk/check-d.sh" "$T/chk/check-b.sh"; run >/dev/null; rc=$?; [ $rc = 1 ] && ok "findings only: exit 1" || no "exit $rc"
rm "$T/chk/check-a.sh" "$T/chk/check-c.sh"; run >/dev/null; rc=$?; [ $rc = 0 ] && ok "clean: exit 0" || no "clean exit $rc"
[ ! -s "$T/st/carded" ] && ok "cleared findings forgotten" || no "state kept"
grep -q 'sysadmin-scan/run-sysadmin-scan.sh' "$D/../security-checks/run-security-checks.sh" && ok "runner has the job line" || no "job line missing"
[ $fail = 0 ] && echo PASS
exit $fail
