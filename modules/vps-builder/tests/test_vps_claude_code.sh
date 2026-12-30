#!/bin/bash
# shellcheck disable=SC1091,SC2016,SC2034
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Role vps_claude_code (#4267): a dry run (--check) on a host with no
# claude-code repo file must pass: the package task is skipped and a
# "would install" line is printed. Nothing is written.
# Needs ansible-playbook (ANSIBLE_PLAYBOOK overrides); skips without it.
R=$(cd "$(dirname "$0")/.." && pwd)/roles
AP=${ANSIBLE_PLAYBOOK:-ansible-playbook}
command -v "$AP" >/dev/null 2>&1 || { echo "SKIP: no ansible-playbook"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -25; fail=$((fail+1)); fi; }
U=vpsclaudetest$$
mkdir repos
cat > play.yml <<'EOS'
- hosts: localhost
  connection: local
  gather_facts: false
  become: false
  roles: [vps_claude_code]
EOS
# The start task skips the key and repo tasks (they need the network
# and root); the repo file stays absent, as on a fresh host.
# shellcheck disable=SC2120
run() { out=$(ANSIBLE_ROLES_PATH=$R ANSIBLE_NOCOLOR=1 "$AP" -i localhost, play.yml --check \
  --start-at-task "Claude Code repo file present?" \
  -e vps_claude_reposdir="$T/repos" -e vps_claude_user=$U "$@" 2>&1); rc=$?; }
run
check "1 dry run passes, failed=0" '[ $rc -eq 0 ] && echo "$out" | grep -qE "failed=0"'
check "2 would-install line printed" 'echo "$out" | grep -q "would install claude-code from its signed repo (dry run)"'
check "3 package task skipped" 'echo "$out" | grep -A2 "TASK \[vps_claude_code : Claude Code package\]" | grep -q "skipping"'
check "4 Home private skipped (account not created in a dry run)" 'echo "$out" | grep -A2 "TASK \[vps_claude_code : Home private\]" | grep -q "skipping"'
check "5 repo dir empty, no test account" '[ -z "$(ls -A repos)" ] && ! id "$U" >/dev/null 2>&1'
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
