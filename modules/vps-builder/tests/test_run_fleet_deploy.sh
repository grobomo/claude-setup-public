#!/bin/sh
# Tests run-fleet-deploy.sh with a fake ansible-playbook (no network).
# shellcheck disable=SC2015,SC2016  # ok/bad always return 0; $(id) is literal on purpose
# Needs: ssh-keygen, ssh-agent, ssh-add. Run: sh tests/test_run_fleet_deploy.sh
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
RUN="$HERE/run-fleet-deploy.sh"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }

# Fake ansible: record args, inventory/known_hosts modes, agent keys.
cat > "$T/fake" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "$OUT/args"
for a in "$@"; do
  case $a in
    */inventory.yml) stat -c %a "$a" > "$OUT/inv_mode"
      dirname "$a" > "$OUT/dir"; stat -c %a "$(dirname "$a")" > "$OUT/dir_mode" ;;
  esac
done
ssh-add -l > "$OUT/agent" 2>&1
exit "${FAKE_RC:-0}"
EOF
chmod +x "$T/fake"
ssh-keygen -q -t ed25519 -N '' -C test -f "$T/key"

export OUT="$T" ANSIBLE_PLAYBOOK="$T/fake"
export FLEET_INVENTORY="all: {hosts: {h1: {}}}"
export FLEET_KNOWN_HOSTS="h1 ssh-ed25519 AAAAtest"
FLEET_SSH_KEY=$(cat "$T/key"); export FLEET_SSH_KEY
export FLEET_TAGS="claude_ro"

run() { sh "$RUN" > "$T/stdout" 2> "$T/stderr"; echo $?; }

# 1. Default: dry run, pinned keys, key in agent, files private.
rc=$(run)
[ "$rc" = 0 ] && ok || bad "default rc=$rc $(cat "$T/stderr")"
grep -qx -- --check "$T/args" && ok || bad "default is not a dry run"
# Public CI logs: --diff would print authorized_keys (addresses).
grep -q -- --diff "$T/args" && bad "--diff in a CI run" || ok
grep -q 'StrictHostKeyChecking=yes' "$T/args" && ok || bad "no strict host keys"
grep -q 'UserKnownHostsFile=.*/known_hosts' "$T/args" && ok || bad "no pinned file"
grep -qx claude_ro "$T/args" && ok || bad "tags not passed"
[ "$(cat "$T/inv_mode")" = 600 ] && ok || bad "inventory mode $(cat "$T/inv_mode")"
[ "$(cat "$T/dir_mode")" = 700 ] && ok || bad "dir mode $(cat "$T/dir_mode")"
grep -q test "$T/agent" && ok || bad "key not in agent: $(cat "$T/agent")"
grep -q PRIVATE "$T/args" && bad "key on command line" || ok
[ ! -e "$(cat "$T/dir")" ] && ok || bad "temp dir left behind"

# 2. Apply mode, limit, claude-ro key.
rc=$(FLEET_CHECK=false FLEET_LIMIT=vps2 FLEET_CLAUDE_RO_PUB="ssh-ed25519 AAAA ro" run)
[ "$rc" = 0 ] && ok || bad "apply rc=$rc"
grep -qx -- --check "$T/args" && bad "apply still --check" || ok
grep -qx vps2 "$T/args" && ok || bad "limit missing"
grep -q '^vps_claude_ro_pubkey_file=.*/claude_ro.pub$' "$T/args" && ok ||
    bad "ro key var missing"

# 2a. Worker control key (#319): alone, and with the ro key
# (one -e "k=v k=v", which ansible splits on spaces).
rc=$(FLEET_WORKER_CTL_PUB="ssh-ed25519 AAAA ctl" run)
[ "$rc" = 0 ] && ok || bad "ctl key rc=$rc"
grep -q '^vps_worker_ctl_pubkey_file=.*/worker_ctl.pub$' "$T/args" &&
    ok || bad "ctl key var missing"
rc=$(FLEET_CLAUDE_RO_PUB="ssh-ed25519 AAAA ro" FLEET_WORKER_CTL_PUB="ssh-ed25519 AAAA ctl" run)
grep -q '^vps_claude_ro_pubkey_file=[^ ]*/claude_ro.pub vps_worker_ctl_pubkey_file=[^ ]*/worker_ctl.pub$' "$T/args" &&
    ok || bad "ro + ctl vars not one -e"
grep -q 'AAAA ctl' "$T/args" && bad "ctl key on command line" || ok

# 2b. Log CA: files passed by path (never the key text), mode 600.
sed -i '/^exit/i for a in "$@"; do case $a in vps_log_ca_key_src=*)\
  stat -c %a "${a#*=}" > "$OUT/ca_mode"; cat "${a#*=}" > "$OUT/ca_key";; esac; done' "$T/fake"
rc=$(FLEET_LOG_CA_CERT="CERTPEM" FLEET_LOG_CA_KEY="KEYPEM" run)
[ "$rc" = 0 ] && ok || bad "log ca rc=$rc $(cat "$T/stderr")"
grep -q '^vps_log_ca_cert_src=.*/log-ca.crt$' "$T/args" && ok || bad "ca cert var"
grep -q '^vps_log_ca_key_src=.*/log-ca.key$' "$T/args" && ok || bad "ca key var"
grep -q KEYPEM "$T/args" && bad "ca key on command line" || ok
[ "$(cat "$T/ca_mode")" = 600 ] && ok || bad "ca key mode $(cat "$T/ca_mode")"
[ "$(cat "$T/ca_key")" = KEYPEM ] && ok || bad "ca key content"
rc=$(run)
grep -q vps_log_ca "$T/args" && bad "ca vars without secrets" || ok

# 3. Ansible failure is passed through.
rc=$(FAKE_RC=4 run)
[ "$rc" = 4 ] && ok || bad "ansible rc not passed: $rc"

# 3b. Public CI log (#68): every host address masked, only on GitHub.
INV='all:
  hosts:
    vps2: {ansible_host: 203.0.113.5}
    vps3:
      ansible_host: "2001:db8::7"
    vps4:
      ansible_host: box.example.org
  vars: {note: 198.51.100.9}'
KH='[203.0.113.5]:2222,vps2 ssh-ed25519 AAAAa
@cert-authority 192.0.2.44 ssh-ed25519 AAAAb
|1|abc=|def= ssh-ed25519 AAAAc
# 192.0.2.99 comment'
rc=$(GITHUB_ACTIONS=true FLEET_INVENTORY="$INV" FLEET_KNOWN_HOSTS="$KH" run)
[ "$rc" = 0 ] && ok || bad "mask rc=$rc $(cat "$T/stderr")"
for h in 203.0.113.5 vps2 2001:db8::7 box.example.org 198.51.100.9 192.0.2.44; do
    grep -qx "::add-mask::$h" "$T/stdout" && ok || bad "not masked: $h"
done
grep -q '::add-mask::|1|' "$T/stdout" && bad "hashed host masked" || ok
grep -q '192.0.2.99' "$T/stdout" && bad "comment line used" || ok
grep -q '::add-mask::$' "$T/stdout" && bad "empty mask" || ok
rc=$(GITHUB_ACTIONS='' FLEET_INVENTORY="$INV" FLEET_KNOWN_HOSTS="$KH" run)
grep -q add-mask "$T/stdout" && bad "masks printed outside CI" || ok

# 4. Refusals (exit 2, ansible never runs).
refuse() {
    rm -f "$T/args"
    rc=$(env "$@" sh "$RUN" 2>/dev/null >/dev/null; echo $?)
    { [ "$rc" = 2 ] && [ ! -e "$T/args" ]; } && ok || bad "not refused: $* (rc=$rc)"
}
refuse FLEET_SSH_KEY=
refuse FLEET_INVENTORY=
refuse FLEET_KNOWN_HOSTS=
refuse FLEET_TAGS=
refuse "FLEET_TAGS=claude_ro --become-user=x"
refuse "FLEET_TAGS=all;id"
refuse "FLEET_LIMIT=-e x=1"
refuse 'FLEET_LIMIT=$(id)'
refuse FLEET_CHECK=yes
refuse FLEET_SSH_KEY=notakey
refuse "FLEET_KNOWN_HOSTS= "
refuse FLEET_LOG_CA_KEY=k
refuse FLEET_LOG_CA_CERT=c

# #68: vps_log_cert signs on the controller
# (delegate_to: localhost) with openssl, so
# the deploy container must install it.
W="$HERE/../../.github/workflows/deploy-fleet.yml"
grep -E 'dnf .*install .*openssl' "$W" >/dev/null && ok || bad "deploy-fleet.yml lacks openssl"

echo "test_run_fleet_deploy: passed $pass, failed $fail"
[ "$fail" = 0 ]
