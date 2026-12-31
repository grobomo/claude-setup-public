#!/bin/bash
# shellcheck disable=SC1091,SC2016,SC2034,SC2120
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Role vps_cis_baseline, tasks/scan.yml (#4365): an oscap error (exit code
# other than 0 or 2) stops the play instead of counting as 0 failing rules.
# A stub oscap on a temp path plays the scans. Needs ansible-playbook
# (ANSIBLE_PLAYBOOK overrides); skips without it.
M=$(cd "$(dirname "$0")/.." && pwd)
AP=${ANSIBLE_PLAYBOOK:-ansible-playbook}
command -v "$AP" >/dev/null 2>&1 || { echo "SKIP: no ansible-playbook"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -25 >&2; fail=$((fail+1)); fi; }
cat > oscap <<'EOS'
#!/bin/sh
# stub: STUB_RC is the exit code, STUB_FAILS the number of fail results.
# With STUB_DIR: the failing titles are in $STUB_DIR/fails (one per line);
# --remediate logs a line to $STUB_DIR/calls and keeps only the first
# STUB_KEEP of them failing.
if [ -n "$STUB_DIR" ]; then
  case " $* " in *" --remediate "*)
    echo remediate >> "$STUB_DIR/calls"
    head -n "${STUB_KEEP:-0}" "$STUB_DIR/fails" > "$STUB_DIR/fails.new"; mv "$STUB_DIR/fails.new" "$STUB_DIR/fails" ;;
  esac
  while read -r t; do echo "Title	$t"; echo "Result	fail"; done < "$STUB_DIR/fails"
  [ -s "$STUB_DIR/fails" ] && exit 2
  exit 0
fi
n=0
while [ "$n" -lt "${STUB_FAILS:-0}" ]; do
  echo "Title	Rule $n"; echo "Result	fail"; n=$((n+1))
done
[ "${STUB_RC:-0}" = 1 ] && echo "OpenSCAP Error: unknown profile" >&2
exit "${STUB_RC:-0}"
EOS
chmod +x oscap
cat > play.yml <<EOS
- hosts: localhost
  connection: local
  become: false
  gather_facts: false
  vars:
    vps_cis_profile: xccdf_org.ssgproject.content_profile_cis_server_l1
    vps_cis_ds: /nonexistent-ds.xml
    vps_cis_rules_file: $M/roles/vps_cis_baseline/files/group-a-rules.txt
    vps_cis_oscap: "{{ oscap_path }}"
    vps_cis_log_dir: "{{ playbook_dir }}"
  tasks:
    - ansible.builtin.include_tasks: $M/roles/vps_cis_baseline/tasks/scan.yml
    - ansible.builtin.debug:
        msg: "counts {{ cis_before.stdout | default('none') }} {{ cis_after.stdout_lines | default([]) | length }}"
EOS
# run OSCAP_PATH [--check]: STUB_RC and STUB_FAILS come from the caller
run() { p=$1; shift; out=$(ANSIBLE_NOCOLOR=1 "$AP" -i localhost, -e "oscap_path=$p" "$@" play.yml 2>&1); rc=$?; }
STUB_RC=1 run "$T/oscap"
check "1 oscap exit 1: play fails, error text shown, no count" '[ $rc -ne 0 ] && echo "$out" | grep -q "unknown profile" && ! echo "$out" | grep -q "counts "'
STUB_RC=2 STUB_FAILS=2 run "$T/oscap"
check "2 exit 2 with two fail results: before count 2" '[ $rc -eq 0 ] && echo "$out" | grep -q "counts 2 "'
STUB_RC=0 run "$T/oscap"
check "3 exit 0: before count 0" '[ $rc -eq 0 ] && echo "$out" | grep -q "counts 0 0"'
STUB_RC=0 run "$T/no-such-oscap" --check
check "4 --check with no oscap: would-scan line, failed=0" '[ $rc -eq 0 ] && echo "$out" | grep -q "would scan" && echo "$out" | grep -q "failed=0"'
# Kept list (#4503): a stub that keeps 2 rules failing after --remediate.
mkdir st; echo ds-v1 > ds.xml
sed -i "s|/nonexistent-ds.xml|$T/ds.xml|" play.yml
printf '%s\n' r0 r1 r2 > st/fails
calls() { grep -c remediate st/calls 2>/dev/null || true; }
export STUB_DIR=$T/st STUB_KEEP=2
run "$T/oscap"
check "5 real run: one --remediate call, kept list holds 2 rules" '[ $rc -eq 0 ] && [ "$(calls)" = 1 ] && [ "$(wc -l < cis-kept-list.txt)" = 3 ] && [ "$(stat -c %a cis-kept-list.txt)" = 600 ]'
run "$T/oscap" --check
check "6 --check rerun: changed=0" '[ $rc -eq 0 ] && echo "$out" | grep -q "changed=0"'
run "$T/oscap"
check "7 second real run: no new --remediate call, changed=0" '[ $rc -eq 0 ] && [ "$(calls)" = 1 ] && echo "$out" | grep -q "changed=0"'
echo r9 >> st/fails
run "$T/oscap"
check "8 a third failing rule: remediates again" '[ $rc -eq 0 ] && [ "$(calls)" = 2 ]'
echo r5 >> st/fails; run "$T/oscap" >/dev/null; echo ds-v2 > ds.xml
run "$T/oscap" --check
check "9 data stream changed: --check reports changed" '[ $rc -eq 0 ] && ! echo "$out" | grep -q "changed=0"'
run "$T/oscap"
check "10 data stream changed: real run remediates again" '[ $rc -eq 0 ] && [ "$(calls)" = 4 ]'
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
