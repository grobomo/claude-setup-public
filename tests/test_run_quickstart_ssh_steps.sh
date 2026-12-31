#!/usr/bin/env bash
# #3826: tools/run-quickstart-ssh-steps runs the quickstart step 3 to 7 boxes against a
# local sshd container. Skips (exit 0, says so) when rootless podman does not work here.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$D/tools/run-quickstart-ssh-steps
bash -n "$T" || { echo "FAIL syntax"; exit 1; }
if ! podman info >/dev/null 2>&1; then echo "SKIP: rootless podman does not work here"; exit 0; fi
fail=0
ck() { if [ "$1" = ok ]; then echo "ok $2"; else echo "FAIL $2"; fail=1; fi; }
# chk COND_RC MSG: ok when COND_RC is 0, else FAIL and the tail of the output
chk() { if [ "$1" = 0 ]; then ck ok "$2"; else ck no "$2 (rc=$rc)"; tail -15 "$O"; fi; }
B=$(podman ps -aq --filter name=qs-sshd- | sort)
O=$(mktemp); trap 'rm -f "$O"' EXIT

timeout 300 "$T" >"$O" 2>&1; rc=$?; O0=$(mktemp); cp "$O" "$O0"; trap 'rm -f "$O" "$M" "$O0"' EXIT
[ $rc = 0 ] && grep -q 'Number of key(s) added: 1' "$O" && grep -q 'PRETTY_NAME=.*AlmaLinux 10' "$O"; chk $? "good run exits 0 with key added and AlmaLinux 10"
grep -q '^ok: uninstall boxes removed the key line, the host key and the phone key; the real known_hosts is unchanged' "$O"; chk $? "good run ran the Uninstall boxes and passed the key, host key and known_hosts checks (#4195)"

timeout 300 "$T" --wrong-password >"$O" 2>&1; rc=$?
[ $rc = 1 ] && grep -q 'FAIL step 6' "$O"; chk $? "wrong password exits 1 and names step 6"

QS_SSHD_EXPECT='AlmaLinux 99' timeout 300 "$T" >"$O" 2>&1; rc=$?
[ $rc = 1 ] && grep -q 'FAIL step 7' "$O"; chk $? "wrong OS name exits 1 and names step 7"

# #4195: a guide copy without the remote sed box leaves the key line on the server.
M=$(mktemp); trap 'rm -f "$O" "$M" "$O0"' EXIT
python3 -I - "$D/wiki/howto/customer-quickstart.md" "$M" <<'EOP'
import sys,re
t=open(sys.argv[1]).read()
n=len(re.findall(r'<!-- ci-skip: [^\n]*-->\n```\n\$R "sed [^\n]*\n```\n',t))
t=re.sub(r'<!-- ci-skip: [^\n]*-->\n```\n\$R "sed [^\n]*\n```\n','',t)
open(sys.argv[2],'w').write(t)
sys.exit(0 if n==1 else 1)
EOP
chk $? "the copy of the guide lost exactly one remote sed box"
timeout 300 "$T" "$M" >"$O" 2>&1; rc=$?
[ $rc = 1 ] && grep -q 'FAIL uninstall' "$O"; chk $? "guide without the remote sed box exits 1 with a FAIL uninstall line (#4195)"

grep -q '^ok: step 7b made qsuser in wheel' "$O0"; chk $? "good run made the Step 7b login in wheel with .ssh 700 and authorized_keys 600 (#4239)"
# #4239: a guide copy whose useradd box has no wheel group exits 1 and names step 7b.
python3 -I - "$D/wiki/howto/customer-quickstart.md" "$M" <<'EOP'
import sys
t=open(sys.argv[1]).read()
n=t.count("useradd -m -G wheel $N")
open(sys.argv[2],'w').write(t.replace("useradd -m -G wheel $N","useradd -m $N"))
sys.exit(0 if n==1 else 1)
EOP
chk $? "the copy of the guide lost the wheel group from useradd"
timeout 300 "$T" "$M" >"$O" 2>&1; rc=$?
[ $rc = 1 ] && grep -q 'FAIL step 7b: id -nG has no wheel' "$O"; chk $? "useradd without wheel exits 1 with FAIL step 7b (#4239)"

grep -q '^ok: leftovers: ' "$O0"; chk $? "good run: the whole-host diff has only lines the keep file allows (#4373)"
# #4373: a guide copy whose step 7 box also writes a file under /etc leaves it behind.
python3 -I - "$D/wiki/howto/customer-quickstart.md" "$M" <<'EOP2'
import sys
t=open(sys.argv[1]).read()
o="grep PRETTY_NAME /etc/os-release\n```"
n=t.count(o)
open(sys.argv[2],'w').write(t.replace(o,"grep PRETTY_NAME /etc/os-release\necho x > /etc/qs-leftover.conf\n```"))
sys.exit(0 if n==1 else 1)
EOP2
chk $? "the copy of the guide got an extra /etc file in step 7"
timeout 300 "$T" "$M" >"$O" 2>&1; rc=$?
[ $rc = 1 ] && grep -q '^FAIL leftover: etc /etc/qs-leftover.conf ' "$O"; chk $? "extra /etc file exits 1 with FAIL leftover naming it (#4373)"

[ "$(podman ps -aq --filter name=qs-sshd- | sort)" = "$B" ]; chk $? "no container left behind"
exit $fail
