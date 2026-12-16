#!/bin/bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# Tests for make-essence-bundle.sh on a fake HOME (written first).
D=$(cd "$(dirname "$0")/.." && pwd)
S="$D/make-essence-bundle.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:0:400}"; fail=$((fail+1)); fi; }

# Fake home: what should go, and what must never go.
H=$T/home; R=$H/proj
P=$H/.claude/projects/$(echo "$R" | tr / -)
mkdir -p $R/modules/essence-tests $P/memory $H/.claude/skills/s1 \
  $H/.ssh $H/.config/gh $H/priv/wiki
echo "rules" > $H/.claude/CLAUDE.md
echo '{"hooks":{}}' > $H/.claude/settings.json
echo "skill" > $H/.claude/skills/s1/SKILL.md
echo "memory" > $P/memory/m.md
echo '{"x":1}' > $P/session.jsonl
echo "KEY" > $H/.ssh/id_ed25519
echo "oauth_token: x" > $H/.config/gh/hosts.yml
echo "notes" > $H/priv/wiki/a.md
echo "secret answer" > $H/priv/essence-me-results.md
run() { HOME=$H REPO=$R PRIVATE_WIKI=$H/priv/wiki bash "$S" "$@"; }

out=$(run $T/b1 2>&1); rc=$?
check "clean: exit 0" '[ $rc = 0 ]'
check "has global CLAUDE.md" '[ -f $T/b1/claude/CLAUDE.md ]'
check "has settings.json" '[ -f $T/b1/claude/settings.json ]'
check "has skills" '[ -f $T/b1/claude/skills/s1/SKILL.md ]'
check "has project memory" '[ -f $T/b1/memory/m.md ]'
check "has private wiki" '[ -f $T/b1/private-wiki/a.md ]'
check "no transcripts" '[ -d $T/b1 ] && ! grep -rq "\"x\":1" $T/b1'
check "no .ssh / gh auth" '[ -d $T/b1 ] && ! grep -rq "KEY\|oauth_token" $T/b1'
check "no hidden ME answers" '[ -d $T/b1 ] && ! grep -rq "secret answer" $T/b1'
check "lists files it bundled" 'echo "$out" | grep -q "memory/m.md"'

# A token in the private wiki: refuse, leave nothing behind.
echo "token gh""p_abcdefghijklmnopqrstuvwxyz0123456789" > $H/priv/wiki/b.md
out=$(run $T/b2 2>&1); rc=$?
check "token: exit 1" '[ $rc = 1 ]'
check "token: names the file" 'echo "$out" | grep -q "private-wiki/b.md"'
check "token: value not printed" '! echo "$out" | grep -q "ghp_abc"'
check "token: no bundle left" '[ ! -e $T/b2 ]'
rm $H/priv/wiki/b.md
printf -- '-----BEGIN OPENSSH PRIV%sATE KEY-----\n' "" > $H/.claude/skills/s1/k
out=$(run $T/b3 2>&1); rc=$?
check "private key: exit 1" '[ $rc = 1 ] && [ ! -e $T/b3 ]'
rm $H/.claude/skills/s1/k

out=$(run $T/b1 2>&1); rc=$?
check "existing output: exit 2" '[ $rc = 2 ]'
out=$(run 2>&1); rc=$?
check "no args: exit 2" '[ $rc = 2 ]'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
