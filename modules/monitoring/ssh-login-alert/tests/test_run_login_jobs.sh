#!/bin/bash
# Tests for the folded login-alert timers (#1862): run-login-jobs and
# the two folded units. No root, no systemd needed (systemd-analyze
# verify is run when present).
# shellcheck disable=SC2016,SC2034
H=$(cd "$(dirname "$0")/.." && pwd)
M=$(cd "$H/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
R=$H/run-login-jobs
J() { out=$(NOW=${NOW:-1000} sh "$R" "$T/lock" "$T/st" "$@" 2>&1); rc=$?; }

# runner
: > "$T/log"
J "a 0 - echo a >> $T/log" "b 0 - echo b >> $T/log"
check "1 jobs run in order" '[ $rc -eq 0 ] && [ "$(tr -d "\n" < "$T/log")" = ab ]'
: > "$T/log"
J "a 0 - echo a >> $T/log; exit 3" "b 0 - echo b >> $T/log"
check "2 a failed job does not stop the next, exit 1, named" '[ $rc -eq 1 ] && [ "$(tr -d "\n" < "$T/log")" = ab ] && echo "$out" | grep -q "job a failed rc=3"'
rm -rf "$T/st"; : > "$T/log"
NOW=1000 J "w 60 - echo w >> $T/log"; NOW=1030 J "w 60 - echo w >> $T/log"; NOW=1060 J "w 60 - echo w >> $T/log"
check "3 cadence guard: 60 s job on a 30 s tick runs every other tick" '[ "$(wc -l < "$T/log")" = 2 ]'
rm -rf "$T/st"; : > "$T/log"
NOW=1000 J "f 60 - exit 1"; NOW=1030 J "f 60 - echo again >> $T/log; exit 1"
check "4 a failed job is retried on the next tick" '[ "$(wc -l < "$T/log")" = 1 ]'
: > "$T/log"
J "n 0 $T/nothere echo n >> $T/log" "b 0 - echo b >> $T/log"
check "5 missing NEED: skipped, logged, exit 0" '[ $rc -eq 0 ] && [ "$(tr -d "\n" < "$T/log")" = b ] && echo "$out" | grep -q "job n skipped"'
J "x abc - true"
check "6 bad EVERY is a failure" '[ $rc -eq 1 ]'
: > "$T/log"
( flock 9; sleep 3 ) 9>"$T/lock" & sleep 0.5
J "a 0 - echo a >> $T/log"
check "7 lock held: nothing runs, exit 0" '[ $rc -eq 0 ] && [ ! -s "$T/log" ] && echo "$out" | grep -q locked'
wait

# units
for u in login-alerts login-root-jobs; do
  s=$H/$u.service
  check "8 $u: exactly one run-login-jobs ExecStart with one lock" '[ "$(grep -c "^ExecStart=.*run-login-jobs " "$s")" = 1 ] && [ "$(grep -c "^ExecStart=" "$s")" = 1 ] && [ "$(grep -c "lock" "$s")" -ge 1 ]'
  f=$(sed -n 's/^OnFailure=//p' "$s")
  check "9 $u: OnFailure= names a unit file that exists" '[ -n "$f" ] && [ -f "$H/$f" ]'
  check "10 $u: Type=oneshot, has a timer" 'grep -qx "Type=oneshot" "$s" && [ -f "$H/$u.timer" ]'
done
check "11 user fold runs both post jobs" 'grep -q post-ssh-logins.py "$H/login-alerts.service" && grep -q post-vpn-logins.py "$H/login-alerts.service"'
check "12 root fold runs copy and snapshot, snapshot every 60 s" 'grep -q copy-sshd-accepted.py "$H/login-root-jobs.service" && grep -q "wg-handshakes-snapshot 60 " "$H/login-root-jobs.service" && grep -q "copy-sshd-accepted 0 " "$H/login-root-jobs.service"'
check "13 old units are gone" '[ -z "$(ls "$M"/*/copy-sshd-accepted.{service,timer} "$M"/*/post-ssh-logins.{service,timer} "$M"/*/post-vpn-logins.{service,timer} "$M"/*/wg-handshakes-snapshot.{service,timer} 2>/dev/null)" ]'
check "14 installers do not enable an old timer" '! grep -h "enable" "$H"/install-*.sh "$M"/vpn-login-alert/install-*.sh | grep -v disable | grep -Eq "(copy-sshd-accepted|post-ssh-logins|post-vpn-logins|wg-handshakes-snapshot)\.timer"'
check "15 timers: user 1 min, root 30 s" 'grep -q "OnUnitActiveSec=1min" "$H/login-alerts.timer" && grep -q "OnUnitActiveSec=30s" "$H/login-root-jobs.timer"'
if command -v systemd-analyze >/dev/null 2>&1; then
  out=$(systemd-analyze verify --man=no "$H/login-alerts.timer" 2>&1 | grep -iE "syntax|unknown|bad" ); check "16 systemd-analyze: no syntax errors" '[ -z "$out" ]'
fi
U=$H/login-root-jobs.service
# Each job drops to its own capabilities (#1873). Run the exact copy-job
# prefix from the unit in a user namespace (fake root, no real root needed).
pref=$(grep -o '"copy-sshd-accepted [^"]*"' "$U" | grep -o 'setpriv [^/]*' | sed 's/ *$//')
if command -v setpriv >/dev/null 2>&1 && unshare -rUm true 2>/dev/null; then
  out=$(unshare -rUm $pref /bin/grep -E "Cap(Bnd|Eff|Prm|Amb)" /proc/self/status | tr -d "\t\n")
  check "17 copy job: CapBnd/CapEff/CapPrm = only CAP_DAC_READ_SEARCH (0x4), CapAmb 0" '[ "$out" = "CapPrm:0000000000000004CapEff:0000000000000004CapBnd:0000000000000004CapAmb:0000000000000000" ]'
  pref2=$(grep -o '"wg-handshakes-snapshot [^"]*"' "$U" | grep -o 'setpriv [^/]*' | sed 's/ *$//')
  out=$(unshare -rUm $pref2 /bin/grep CapBnd /proc/self/status | tr -d "\t\n")
  check "18 snapshot job: bounding set = NET_ADMIN + CHOWN only (0x1001)" '[ "$out" = "CapBnd:0000000000001001" ]'
else echo "SKIP  17-18 (no setpriv or user namespaces here)"; fi
check "19 unit forbids IP sockets (AF_UNIX AF_NETLINK only) and drops IP" 'grep -qx "RestrictAddressFamilies=AF_UNIX AF_NETLINK" "$U" && grep -qx "IPAddressDeny=any" "$U"'
check "20 both jobs go through setpriv; unit bounding set has no more than the 3 job caps + SETPCAP" '[ "$(grep -c "exec /usr/bin/setpriv " "$U")" = 2 ] && grep -qx "CapabilityBoundingSet=CAP_DAC_READ_SEARCH CAP_NET_ADMIN CAP_CHOWN CAP_SETPCAP" "$U"'
if command -v systemd-analyze >/dev/null 2>&1; then
  sc=$(systemd-analyze security --offline=true "$U" 2>&1 | tail -1 | grep -o "level for [^:]*: [0-9.]*" | grep -o "[0-9.]*$")
  check "21 exposure of the folded unit ($sc) is not worse than the old copy unit (5.2)" '[ -z "$sc" ] || [ "$(echo "$sc <= 5.2" | bc 2>/dev/null || python3 -c "print(int($sc <= 5.2))")" = 1 ]'
fi
echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
