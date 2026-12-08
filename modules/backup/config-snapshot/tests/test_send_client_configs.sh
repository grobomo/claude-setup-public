#!/usr/bin/env bash
# Tests for send-client-configs.sh: a stub ssh runs the remote command
# locally inside a fake server home. No network.
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/send-client-configs.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/bin" "$T/phone/.ssh" "$T/srv"
printf '#!/bin/sh\necho "$1" >> "%s/hosts"\nshift; cd "%s/srv" && sh -c "$1"\n' "$T" "$T" > "$T/bin/ssh"; chmod +x "$T/bin/ssh"
export PATH=$T/bin:$PATH HOME=$T/phone
echo "alias ll='ls -l'" > "$T/phone/.profile"
echo "set number" > "$T/phone/.vimrc"
echo "Host srv" > "$T/phone/.ssh/config"
echo "PRIVATE" > "$T/phone/.ssh/id_ed25519"
echo "x" > "$T/phone/weird name"
C=$T/srv/claude-setup-personal/client
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
out=$(sh "$S" 2>&1); rc=$?
check "1 no host: usage, exit 2" '[ $rc -eq 2 ]'
out=$(sh "$S" myhost 2>&1); rc=$?
check "2 default: .profile sent, content intact, to the given host" '[ $rc -eq 0 ] && cmp -s "$T/phone/.profile" "$C/.profile" && grep -qx myhost "$T/hosts"'
out=$(sh "$S" myhost .vimrc "$HOME/.ssh/config" 2>&1); rc=$?
check "3 more files by name (also \$HOME/...), subfolder kept" '[ $rc -eq 0 ] && [ -f "$C/.vimrc" ] && [ -f "$C/.ssh/config" ]'
out=$(sh "$S" myhost .ssh/id_ed25519 2>&1)
check "4 private key never sent" '[[ "$out" == *"never sent"* ]] && [ ! -e "$C/.ssh/id_ed25519" ]'
out=$(sh "$S" myhost "weird name" ../etc/passwd /etc/passwd .missing 2>&1); rc=$?
check "5 odd names, paths outside home, missing files: skipped, said" '[[ "$out" == *"unusual characters"* && "$out" == *"inside your home"* && "$out" == *"not found"* ]] && [ "$(find "$T/srv" -name passwd | wc -l)" = 0 ]'
printf '#!/bin/sh\nexit 255\n' > "$T/bin/ssh"
out=$(sh "$S" myhost 2>&1); rc=$?
check "6 ssh fails: FAILED, exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"FAILED .profile"* ]]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
