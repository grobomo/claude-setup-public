#!/bin/bash
# Tests for post-security-digest.py with a fake journalctl (prints a file
# of JSON lines) and a fake gh. No network.
# shellcheck disable=SC2016,SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf '#!/bin/sh\necho "$*" > "%s/jargs"; cat "$FJ"\n' "$T" > "$T/journalctl"
cat > "$T/gh" <<'G'
#!/bin/sh
[ -e "$FGHFAIL" ] && { echo "HTTP 502" >&2; exit 1; }
for a; do case "$a" in body=*) printf '%s\n' "$a" > "$BODY";; esac; done; echo "{}"
G
cat > "$T/ausearch" <<'A'
#!/bin/sh
echo "$*" >> "$AARGS"
case "$(cat "$AMODE" 2>/dev/null)" in
  none) echo "<no matches>" >&2; exit 1 ;;
  denied) echo "Error opening /var/log/audit/audit.log (Permission denied)" >&2; exit 1 ;;
esac
case "$*" in *tokenread*)
  [ "$(cat "$TMODE" 2>/dev/null)" = hit ] || { echo "<no matches>" >&2; exit 1; }
  printf 'type=SYSCALL msg=audit(1.1:5): arch=c000003e syscall=257 success=yes exit=3 comm="cat" exe="/usr/bin/cat" key="tokenread"\n'
  printf 'type=SYSCALL msg=audit(1.1:6): arch=c000003e syscall=257 success=yes exit=3 comm="cat" exe="/usr/bin/cat" key="tokenread"\n'
  printf 'type=SYSCALL msg=audit(1.1:7): arch=c000003e syscall=44 success=yes exit=1104 comm="auditctl" exe="/usr/sbin/auditctl" key=(null)\n'
  printf 'type=CONFIG_CHANGE msg=audit(1.1:7): auid=1000 ses=9 op=add_rule key="tokenread" list=4 res=1\n'
  exit 0 ;;
esac
printf 'type=SYSCALL msg=audit(1.1:2): arch=c000003e syscall=59 success=yes exit=0 comm="dnf" exe="/usr/bin/python3.12" key="rootcmd"\n'
printf 'type=SYSCALL msg=audit(1.1:3): arch=c000003e syscall=59 success=yes exit=0 comm="grep" exe="/usr/bin/grep" key="rootcmd"\n'
printf 'type=SYSCALL msg=audit(1.1:4): arch=c000003e syscall=59 success=yes exit=0 comm="grep" exe="/usr/bin/grep" key="rootcmd"\n'
A
chmod +x "$T/journalctl" "$T/gh" "$T/ausearch"
export JOURNALCTL=$T/journalctl GH=$T/gh FJ=$T/j BODY=$T/body FGHFAIL=$T/fail \
  AUSEARCH=$T/ausearch AARGS=$T/aargs AMODE=$T/amode TMODE=$T/tmode \
  DIGEST_REPO=o/priv DIGEST_ISSUE=4 TZ=UTC
j() { printf '{"SYSLOG_IDENTIFIER":"%s","__REALTIME_TIMESTAMP":"1796700000000000","MESSAGE":"%s"}\n' "$1" "$2" >> "$FJ"; }
P="python3 -I $D/post-security-digest.py"
: > "$FJ"
j sshd-session "Accepted publickey for alice from 198.51.100.7 port 5000 ssh2: ED25519 SHA256:abc"
j sshd-session "Accepted publickey for alice from 198.51.100.7 port 5001 ssh2: ED25519 SHA256:abc"
for i in 1 2 3; do j sshd-session "Invalid user bob$i from 203.0.113.9 port 400$i"; done
j sshd-session "Failed password for invalid user bob1 from 203.0.113.9 port 4001 ssh2"
j sshd-session "Invalid user eve from 192.0.2.44 port 4100"
j sudo "alice : TTY=pts/0 ; PWD=/home/alice ; USER=root ; COMMAND=/usr/bin/grubby --info ALL"
j sudo "pam_unix(sudo:auth): authentication failure; logname=alice uid=1000"
j sshd-session "Server listening on 0.0.0.0 port 22."
out=$($P); rc=$?
check "1 exit 0, one comment to the digest issue" '[ $rc -eq 0 ] && [ -s "$BODY" ]'
check "2 [L4 security-digest] tag (#434; the secretary ignores it)" 'head -c 26 "$BODY" | grep -q "body=\[L4 security-digest\] "'
check "3 logins: count 2, grouped by user+IP+method" 'grep -q "SSH logins: 2" "$BODY" && grep -q "alice from 198.51.100.7 (publickey) x2" "$BODY"'
check "4 failed attempts: 5 from 2 IPs, top IP first" 'grep -q "Failed SSH attempts: 5 from 2 IPs" "$BODY" && grep -q "203.0.113.9: 4" "$BODY"'
check "5 sudo commands listed, sudo auth failures counted" 'grep -q "/usr/bin/grubby --info ALL" "$BODY" && grep -q "sudo password failures: 1" "$BODY"'
check "6 no password logins: says so" 'grep -q "Password logins: 0" "$BODY"'
check "7 asks journalctl for 24 h of sshd + sudo" 'grep -q -- "--since" "$T/jargs" && grep -q "sshd" "$T/jargs" && grep -q "sudo" "$T/jargs"'
j sshd-session "Accepted password for alice from 192.0.2.5 port 6000 ssh2"
out=$($P)
check "8 a password login: loud line" 'grep -q "Password logins: 1 -- key-only login should forbid" "$BODY"'
: > "$FJ"; rm -f "$BODY"; out=$($P); rc=$?
check "9 quiet day: still posts (silence = digest broken)" '[ $rc -eq 0 ] && grep -q "SSH logins: 0" "$BODY"'
touch "$FGHFAIL"; out=$($P 2>&1); rc=$?
check "10 GitHub down: exit 1, error shown" '[ $rc -eq 1 ] && [[ "$out" == *"post failed"* ]]'
rm -f "$FGHFAIL"; out=$(DIGEST_REPO='' $P 2>&1); rc=$?
check "11 no config: exit 2, names the variable" '[ $rc -eq 2 ] && [[ "$out" == *DIGEST_REPO* ]]'
: > "$FJ"; rm -f "$T/amode"; out=$($P)
check "12 root commands: count 3, top program first" 'grep -q "root commands (audit, by logged-in users): 3" "$BODY" && grep -A1 "top programs" "$BODY" | grep -q "/usr/bin/grep: 2"'
check "13 asks ausearch for key rootcmd since a start time" 'grep -q -- "-k rootcmd -ts" "$T/aargs"'
echo none > "$T/amode"; out=$($P)
check "14 no audit matches (exit 1): reported as 0, not an error" 'grep -q "root commands (audit, by logged-in users): 0$" "$BODY"'
echo denied > "$T/amode"; out=$($P); rc=$?
check "15 unreadable audit log: says could not read, still posts" '[ $rc -eq 0 ] && grep -q "could not read the audit log" "$BODY"'
check "16 unreadable: token line says could not read too" 'grep -q "token reads by others (audit): could not read" "$BODY"'
rm -f "$T/amode" "$T/aargs"; out=$($P)
check "17 no token reads: line says 0" 'grep -q "token reads by others (audit): 0$" "$BODY"'
check "18 asks ausearch for key tokenread" 'grep -q -- "-k tokenread -ts" "$T/aargs"'
echo hit > "$T/tmode"; out=$($P)
check "19 token reads: count 2, program, how to check" 'grep -q "token reads by others (audit): 2 -- 0 is normal" "$BODY" && grep -q "/usr/bin/cat: 2" "$BODY"'
check "19b rule load (CONFIG_CHANGE) is not a read" '! grep -q auditctl "$BODY"'
check "20 root commands line not mixed up with tokens" 'grep -q "by logged-in users): 3" "$BODY"'
# 21-23: big input streams (#361). 1.5M journal lines + 1.5M audit events.
python3 -c '
import json
for i in range(1500000):
    print(json.dumps({"SYSLOG_IDENTIFIER":"sshd-session","MESSAGE":"Invalid user u%d from 203.0.113.%d port 1" % (i, i % 250)}))
print(json.dumps({"SYSLOG_IDENTIFIER":"sudo","MESSAGE":"alice : COMMAND=/bin/ls"}))' > "$FJ"
cat > "$T/ausearch" <<'A'
#!/bin/sh
python3 -c '
for i in range(1500000):
    print("----"); print("type=SYSCALL msg=audit(1.1:%d): exe=\"/usr/bin/cat\" key=\"rootcmd\"" % i)'
A
rm -f "$BODY" "$T/amode"
out=$(ulimit -v 200000; $P 2>&1); rc=$?
check "21 big input under a 200 MB address-space cap: posts" '[ $rc -eq 0 ] && grep -q "Failed SSH attempts: 1500000 from 250 IPs" "$BODY"'
check "22 big audit output counted" 'grep -q "root commands (audit, by logged-in users): 1500000" "$BODY"'
check "23 sudo line still counted" 'grep -q "sudo commands: 1" "$BODY"'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
