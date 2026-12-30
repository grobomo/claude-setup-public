#!/bin/bash
# shellcheck disable=SC1091,SC2016,SC2034
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Role vps_ssh_key_only (#4254) with a stub in place of the real script.
# Needs ansible-playbook (ANSIBLE_PLAYBOOK overrides); skips without it.
# shellcheck disable=SC2016,SC2034
R=$(cd "$(dirname "$0")/.." && pwd)/roles
AP=${ANSIBLE_PLAYBOOK:-ansible-playbook}
command -v "$AP" >/dev/null 2>&1 || { echo "SKIP: no ansible-playbook"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -15; fail=$((fail+1)); fi; }
cat > stub.sh <<'EOS'
#!/bin/sh
# stub: log the call and stdin; status answers from $T/answer
# (line 1: password yes/no; optional line 2: the trial line)
echo "ARGS $*" >> "$STUBLOG"
if [ "$1" = status ]; then echo "password login: $(sed -n 1p "$STUBANS")"; sed -n 2p "$STUBANS"; exit 0; fi
echo "STDIN $(cat)" >> "$STUBLOG"
echo "stub output for $1"
EOS
cat > play.yml <<'EOS'
- hosts: localhost
  connection: local
  gather_facts: false
  roles: [vps_ssh_key_only]
EOS
export STUBLOG=$T/log STUBANS=$T/answer
# run ANSWER EXTRA...: plays the role with the stub
# A second line in ANSWER is the trial line; the stub is then put at dest
# first (a --check run copies nothing, so status could not be asked).
run() { printf '%s\n' "$1" > answer; shift; : > log; rm -f dest.sh
  [ "$(wc -l < answer)" -gt 1 ] && { cp stub.sh dest.sh; : > log; }
  out=$(ANSIBLE_ROLES_PATH=$R ANSIBLE_NOCOLOR=1 "$AP" -i localhost, play.yml \
    -e vps_key_only_script="$T/stub.sh" -e vps_key_only_dest="$T/dest.sh" \
    -e vps_key_only_owner="$(id -un)" -e vps_key_only_become=false "$@" 2>&1); rc=$?; }
applies() { grep -c '^ARGS apply' log; }

run yes
check "1 password yes: one apply with the local minutes, yes on stdin" '[ $rc -eq 0 ] && [ "$(applies)" = 1 ] && grep -qx "ARGS apply 10" log && grep -qx "STDIN yes" log'
check "1b local: no confirm; says to log in again" '! grep -q "^ARGS confirm" log && echo "$out" | grep -q "log in again with your key"'
run yes -e vps_key_only_minutes_local=7
check "1c minutes come from the variable" 'grep -qx "ARGS apply 7" log'
run no
check "2 password no: no apply, changed=0" '[ $rc -eq 0 ] && [ "$(applies)" = 0 ] && echo "$out" | grep -qE "changed=0 .*failed=0"'
run yes --check
check "3 --check: no apply, would-change line" '[ $rc -eq 0 ] && [ "$(applies)" = 0 ] && echo "$out" | grep -q "would change: ssh password login off"'
run yes -e vps_key_only_local=false
check "4 ssh: apply (script default minutes), then confirm with yes" '[ $rc -eq 0 ] && [ "$(applies)" = 1 ] && grep -qx "ARGS apply" log && grep -qx "ARGS confirm" log && [ "$(grep -c "^STDIN yes" log)" = 2 ] && ! echo "$out" | grep -q "log in again with your key"'
run yes --check
check "5 --check password yes: changed=1" 'echo "$out" | grep -qE "changed=1 .*failed=0"'
run "$(printf 'no\ntrial: running, no key login yet')" --check
check "6 --check unconfirmed trial: says log in again, no apply, changed=1" '[ $rc -eq 0 ] && [ "$(applies)" = 0 ] && ! grep -q "^ARGS confirm" log && echo "$out" | grep -q "Log in again with your key" && echo "$out" | grep -qE "changed=1 .*failed=0"'
run "$(printf 'no\ntrial: done, change kept')" --check
check "7 --check trial done: changed=0" '[ $rc -eq 0 ] && ! echo "$out" | grep -q "Log in again with your key" && echo "$out" | grep -qE "changed=0 .*failed=0"'
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
