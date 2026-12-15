#!/bin/bash
# shellcheck disable=SC2034,SC2155  # vars read inside eval in t()
# Test tools/setup-worker-account with a fake HOME (no real worker,
# no sudo): RUN runs steps as me with HOME=fake; a local bare repo
# stands in for GitHub; PREP is a stub first-run script.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 failn=0
t() { if eval "$2"; then pass=$((pass+1)); else failn=$((failn+1)); echo "FAIL: $1"; fi; }
mkdir -p "$T/home" "$T/src"
printf '#!/bin/sh\necho fake gh\n' >"$T/src/gh"
git init -q --bare "$T/repo.git"
cat >"$T/prep.sh" <<'EOF'
mkdir -p "$HOME/.claude"
f=$HOME/.claude/settings.json
[ -s "$f" ] || echo '{}' >"$f"
python3 -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d.setdefault("permissions",{})["defaultMode"]="bypassPermissions";json.dump(d,open(p,"w"))' "$f"
EOF
export RUN="env HOME=$T/home" GH_BIN=$T/src/gh REPO_URL=$T/repo.git \
  ME=$(id -un) PREP=$T/prep.sh SKIP_RULES=1
S=$R/tools/setup-worker-account

t "usage: no user -> 2" '"$S" >/dev/null 2>&1; [ $? = 2 ]'
t "usage: bad user -> 2" '"$S" root >/dev/null 2>&1; [ $? = 2 ]'
t "check on empty home fails" '! "$S" --check claude3 >/dev/null 2>&1'
printf '#!/bin/sh\necho "$*" >>"%s/board.log"\n' "$T" >"$T/board"; chmod +x "$T/board"
export BOARD=$T/board
out=$("$S" claude3 2>&1); rc=$?
t "step 8: board ensure-agent claude3 (#665)" '[ "$(cat "$T/board.log")" = "ensure-agent claude3" ]'
t "setup exit 0" '[ $rc = 0 ]'
t "no FAIL lines" '! grep -q FAIL <<<"$out"'
t "gh installed, 755" '[ -x "$T/home/.local/bin/gh" ]'
t "hook added once" '[ "$(grep -c record-claude-status "$T/home/.claude/settings.json")" = 1 ]'
t "notice hook added once" '[ "$(grep -c worker-p0-notice "$T/home/.claude/settings.json")" = 1 ]'
t "notice hook installed" '[ -x "$T/home/.local/bin/worker-p0-notice.py" ]'
t "bypass kept" 'grep -q bypassPermissions "$T/home/.claude/settings.json"'
t "default ACL" 'getfacl -p "$T/home/.local/state/claude-setup/status" | grep -q "^default:user:$ME:r--"'
t "git name" '[ "$(HOME=$T/home git config --global user.name)" = claude3 ]'
"$S" claude3 >/dev/null 2>&1; rc=$?
t "second run idempotent" '[ $rc = 0 ] && [ "$(grep -c record-claude-status "$T/home/.claude/settings.json")" = 1 ]'
rm -f "$T/board.log"; "$S" --check claude3 >/dev/null 2>&1
t "check-only does not touch the board (#665)" '[ ! -e "$T/board.log" ]'
printf '#!/bin/sh\nexit 1\n' >"$T/board"
out=$("$S" claude3 2>&1); rc=$?
t "ensure-agent failure only warns (#665)" '[ $rc = 0 ] && grep -q "step 8 failed" <<<"$out"'
# mutations: each verify check must notice its own damage
echo x >>"$T/home/.local/bin/gh"
t "M1 changed gh -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
t "re-run repairs gh" '"$S" --check claude3 >/dev/null 2>&1'
echo '{}' >"$T/home/.claude/settings.json"
t "M2 lost hook -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
setfacl -k "$T/home/.local/state/claude-setup/status"
t "M3 lost ACL -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
HOME=$T/home git config --global user.name wrong
t "M4 git name -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
rm "$T/home/.local/bin/worker-p0-notice.py"
t "M5 lost notice hook file -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["hooks"]["PreToolUse"]=[e for e in d["hooks"]["PreToolUse"] if "worker-p0" not in str(e)];json.dump(d,open(p,"w"))' "$T/home/.claude/settings.json"
t "M6 lost notice hook entry -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
t "attribution hidden after setup" 'grep -q "\"pr\": \"\"" "$T/home/.claude/settings.json"'
t "bypass kept with attribution" 'grep -q bypassPermissions "$T/home/.claude/settings.json"'
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));del d["attribution"];json.dump(d,open(p,"w"))' "$T/home/.claude/settings.json"
t "M7 no attribution.pr -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
t "re-run restores attribution.pr" '"$S" --check claude3 >/dev/null 2>&1'
echo "setup_worker_account: $pass passed, $failn failed"
[ $failn = 0 ]
