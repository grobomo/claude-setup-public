#!/bin/sh
# shellcheck disable=SC2016,SC2034
# Tests install-log-sender-local.sh and log-sender-local.yml (#68):
# input checks, and what is handed to ansible (a fake ansible-playbook
# records its arguments). No ansible or root needed.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; T=$(realpath "$T")
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -8; fail=$((fail+1)); fi; }
mkdir "$T/bin"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/args"\n' "$T" > "$T/bin/ansible-playbook"
chmod +x "$T/bin/ansible-playbook"
echo k > "$T/key"; echo c > "$T/crt"; : > "$T/empty"
run() { rm -f "$T/args"; out=$(PATH="$T/bin:$PATH" sh "$D/install-log-sender-local.sh" "$@" 2>&1); rc=$?; }

run web1 "$T/key" "$T/crt" 203.0.113.10 log1.example.org
check "1 good input: ansible runs the local playbook" '[ $rc -eq 0 ] && grep -qx log-sender-local.yml "$T/args"'
check "2 values go in as one JSON -e" 'grep -q "\"vps_log_server\":\"203.0.113.10\"" "$T/args" && grep -qx "localhost," "$T/args"'
check "3 no --check by default" '! grep -qx -- --check "$T/args"'
run --check web1 "$T/key" "$T/crt" 203.0.113.10 log1.example.org
check "4 --check is passed on" 'grep -qx -- --check "$T/args"'
run web1 "$T/key" "$T/crt" 203.0.113.10
check "5 too few arguments: refused (2)" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
run 'web1";x' "$T/key" "$T/crt" 203.0.113.10 log1.example.org
check "6 bad name (quote): refused, ansible not run" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
run web1 "$T/key" "$T/crt" '203.0.113.10 -e x=1' log1.example.org
check "7 bad server address: refused" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
run web1 "$T/empty" "$T/crt" 203.0.113.10 log1.example.org
check "8 empty key file: refused" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
run web1 key "$T/crt" 203.0.113.10 log1.example.org
check "9 relative path: refused" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
run web1 "$T/nope" "$T/crt" 203.0.113.10 log1.example.org
check "10 missing cert/key file: refused" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
check "11 playbook uses a pre-signed cert and the sender role" \
  'grep -q "vps_log_presigned_cert: \"{{ vps_log_cert }}\"" "$D/log-sender-local.yml" && grep -q "role: vps_log_sender" "$D/log-sender-local.yml"'
check "12 playbook keeps the key root-only (0600)" \
  'grep -A6 "Host key in place" "$D/log-sender-local.yml" | grep -q "mode: \"0600\""'
check "13 playbook CA cert exists in repo" '[ -s "$D/files/fleet-log-ca.crt" ]'
ln -s "$T/crt" "$T/lkey"; ln -s "$T/key" "$T/lcrt"
run web1 "$T/lkey" "$T/crt" 203.0.113.10 log1.example.org
check "14 symlink key: refused, ansible not run" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
run web1 "$T/key" "$T/lcrt" 203.0.113.10 log1.example.org
check "15 symlink cert: refused, ansible not run" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
run web1 "$T" "$T/crt" 203.0.113.10 log1.example.org
check "16 key is a directory: refused" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
mkdir "$T/sub"; echo k > "$T/sub/key"; ln -s "$T/sub" "$T/lnk"
run web1 "$T/sub/../key" "$T/crt" 203.0.113.10 log1.example.org
check "17 '..' in the path: refused, ansible not run" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
run web1 "$T/lnk/key" "$T/crt" 203.0.113.10 log1.example.org
check "18 symlinked parent dir: refused, ansible not run" '[ $rc -eq 2 ] && [ ! -e "$T/args" ]'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
