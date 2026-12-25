#!/bin/bash
# apply-approval-requests.py -> master-log: vps-builder.applied / .failed (#2980).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# A=path overrides the script (mutation checks).
R=$(cd "$(dirname "$0")/.." && pwd)
A=${A:-$R/modules/vps-builder/apply-approval-requests.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if ! eval "$2"; then echo "FAIL: $1"; fail=1; fi; }
ssh-keygen -q -t ed25519 -N "" -C test -f "$T/key"
cat > "$T/fake" <<'EOS'
#!/bin/sh
for a in "$@"; do [ "$a" = fail_tag ] && exit 3; done
exit 0
EOS
chmod +x "$T/fake"
export MASTER_LOG_DIR=$T/ml MASTER_LOG_CMD=$R/tools/master-log MASTER_LOG_JOURNAL=0
J=$MASTER_LOG_DIR/master.jsonl
go() { # go JSON -> rc in $RC
  printf '%s' "$1" > "$T/q.json"; rm -rf "$T/ml" "$T/certs"
  ANSIBLE_PLAYBOOK=$T/fake FLEET_INVENTORY="all: {hosts: {h1: {}}}" \
    FLEET_KNOWN_HOSTS="h1 ssh-ed25519 AAAAtest" FLEET_SSH_KEY="$(cat "$T/key")" \
    python3 -I "$A" "$T/q.json" "$T/certs" > "$T/out" 2> "$T/err"; RC=$?
}
lines() { [ -f "$J" ] && wc -l < "$J" | tr -d ' ' || echo 0; }
OK='{"kind":"deploy-fleet","tags":"a"}'
BAD='{"kind":"deploy-fleet","tags":"fail_tag"}'
go "[$OK]"
chk "1 applied: rc 0, one line, part vps-builder, level 1" \
  '[ $RC = 0 ] && [ "$(lines)" = 1 ] && grep -q "vps-builder.applied" "$J" && grep -q "\"vps-builder\"" "$J" && grep -q "\"level\": *1" "$J"'
go "[$OK,$BAD]"
chk "2 mixed: rc 1, one applied, one failed at level 2" \
  '[ $RC = 1 ] && [ "$(grep -c vps-builder.applied "$J")" = 1 ] && [ "$(grep -c vps-builder.failed "$J")" = 1 ] && grep vps-builder.failed "$J" | grep -q "\"level\": *2"'
go '[]'
chk "3 quiet: empty queue writes no line" '[ $RC = 0 ] && [ "$(lines)" = 0 ]'
go '[{"kind":"rm-rf"}]'
chk "4 refused queue: rc 2, one failed line" \
  '[ $RC = 2 ] && [ "$(lines)" = 1 ] && grep -q vps-builder.failed "$J"'
MASTER_LOG_CMD=/nonexistent go "[$OK,$BAD]"
chk "5 missing writer: same rc, results line" '[ $RC = 1 ] && grep -qx "results: ok=1 failed=1" "$T/out"'
printf '#!/bin/sh\nexit 3\n' > "$T/bad"; chmod +x "$T/bad"
MASTER_LOG_CMD=$T/bad go "[$OK]"
chk "6 failing writer: rc 0" '[ $RC = 0 ] && grep -qx "results: ok=1 failed=0" "$T/out"'
[ $fail = 0 ] && echo "ok" || exit 1
