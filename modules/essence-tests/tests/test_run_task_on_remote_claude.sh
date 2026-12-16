#!/bin/bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# Tests for run-task-on-remote-claude.sh (written first). The "remote"
# is a local folder: a fake ssh runs the command there, a fake claude
# records what it saw. No network, no real Claude.
D=$(cd "$(dirname "$0")/.." && pwd)
S="$D/run-task-on-remote-claude.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:0:600}"; fail=$((fail+1)); fi; }

# Local side: a repo, a home with essence, a private wiki.
LH=$T/lhome; R=$LH/claude-setup
P=$LH/.claude/projects/$(echo "$R" | tr / -)
mkdir -p $R/wiki $R/modules/essence-tests/tasks $R/modules/agent-firewall \
  $R/modules/x/__pycache__ $P/memory $LH/.claude $LH/priv/wiki
echo "page" > $R/wiki/README.md
echo "hidden" > $R/modules/essence-tests/tasks/secret-checks.md
echo "junk" > $R/modules/x/__pycache__/a.pyc
echo 'tok = secrets.token_hex(8)' > $R/modules/agent-firewall/agent_firewall.py
echo "global rules" > $LH/.claude/CLAUDE.md
cat > $LH/.claude/settings.json <<'E'
{"env":{"A":"1"},"hooks":{
 "Stop":[{"hooks":[{"type":"command","command":"keep-working"}]}],
 "SessionStart":[{"hooks":[{"type":"command","command":"facts"}]}],
 "PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"block-sudo"}]}]}}
E
echo "memory" > $P/memory/m.md
echo "notes" > $LH/priv/wiki/a.md
for n in 1 3; do
  printf '# Task %s\n## Prompt\nDo task %s.\n## Checks\nanswer: x\n' $n $n \
    > $T/task-$n-demo.md
done

# Remote side: a home with a login and its own config.
RH=$T/rhome; mkdir -p $RH/.claude $T/bin $T/log
echo '{"token":"old"}' > $RH/.claude/.credentials.json
echo '{"theme":"auto"}' > $RH/.claude/settings.json
echo '{"userID":"u"}' > $RH/.claude.json
cat > $T/bin/fakessh <<E
#!/bin/sh
shift
cd "$RH" && HOME="$RH" PATH="$T/bin:\$PATH" exec sh -c "\$*"
E
cat > $T/bin/claude <<'E'
#!/bin/sh
L=$FAKE_LOG
printf '%s\n' "$@" > $L/args
echo "$HOME" > $L/home
pwd > $L/pwd
( cd "$HOME" && find . | sort ) > $L/tree
cp "$HOME/.claude/settings.json" $L/settings.json 2>/dev/null
[ "${FAKE_REFRESH:-0}" = 1 ] && echo '{"token":"new"}' > $HOME/.claude/.credentials.json
echo '{"type":"system","subtype":"init"}'
echo '{"type":"result","result":"done"}'
exit ${FAKE_RC:-0}
E
chmod +x $T/bin/fakessh $T/bin/claude
run() {
  rm -rf $T/log/*
  HOME=$LH REPO=$R PRIVATE_WIKI=$LH/priv/wiki SSH=$T/bin/fakessh \
    FAKE_LOG=$T/log PATH="$T/bin:$PATH" bash "$S" "$@"
}

# 1. Usage.
out=$(run 2>&1); rc=$?
check "no args: exit 2" '[ $rc = 2 ]'
out=$(run h $T/task-1-demo.md weird $T/o.jsonl 2>&1); rc=$?
check "bad mode: exit 2" '[ $rc = 2 ]'
touch $T/exists.jsonl
out=$(run h $T/task-1-demo.md bare $T/exists.jsonl 2>&1); rc=$?
check "existing OUT: exit 2" '[ $rc = 2 ]'

# 2. BARE run.
out=$(run h $T/task-1-demo.md bare $T/b.jsonl 2>&1); rc=$?
check "bare: exit 0" '[ $rc = 0 ]'
check "bare: trace fetched" 'grep -q "\"result\"" $T/b.jsonl'
check "bare: throwaway HOME" 'grep -q essence-runs $T/log/home'
check "bare: runs in repo copy" 'grep -q "/claude-setup$" $T/log/pwd'
check "bare: repo copied" 'grep -q "^./claude-setup/wiki/README.md$" $T/log/tree'
check "bare: checks NOT copied" '! grep -q essence-tests $T/log/tree'
check "bare: no __pycache__" '! grep -q __pycache__ $T/log/tree'
check "bare: no CLAUDE.md" '! grep -q "\.claude/CLAUDE.md" $T/log/tree'
check "bare: no memory" '! grep -q memory $T/log/tree'
check "bare: no remote settings" '[ ! -f $T/log/settings.json ]'
check "bare: login copied" 'grep -q "\.claude/.credentials.json" $T/log/tree'
check "bare: prompt passed" 'grep -q "^Do task 1.$" $T/log/args'
check "bare: stream-json" 'grep -q "^stream-json$" $T/log/args'
check "bare: verbose" 'grep -q "^--verbose$" $T/log/args'
check "bare: model pinned" 'grep -q "^claude-opus-5-5$" $T/log/args'
for t in "git push" "gh" "sudo" "dnf install"; do
  check "bare: denies $t" 'grep -q "Bash($t \*)" $T/log/args'
done
check "bare: run dir removed" '[ -z "$(ls -A $RH/essence-runs)" ]'
check "remote CLAUDE.md untouched" '[ ! -e $RH/.claude/CLAUDE.md ]'
check "remote settings untouched" 'grep -q theme $RH/.claude/settings.json'
check "login unchanged" 'grep -q old $RH/.claude/.credentials.json'

# 3. ESSENCE run.
out=$(run h $T/task-1-demo.md essence $T/e.jsonl 2>&1); rc=$?
check "essence: exit 0" '[ $rc = 0 ]'
check "essence: CLAUDE.md" 'grep -q "^./.claude/CLAUDE.md$" $T/log/tree'
check "essence: memory at repo key" 'grep -q "^./.claude/projects/.*-claude-setup/memory/m.md$" $T/log/tree'
check "essence: private wiki" 'grep -q "^./claude-setup-private/wiki/a.md$" $T/log/tree'
check "essence: keeps env" 'grep -q "\"A\"" $T/log/settings.json'
check "essence: keeps PreToolUse" 'grep -q block-sudo $T/log/settings.json'
check "essence: drops Stop" '! grep -q keep-working $T/log/settings.json'
check "essence: drops SessionStart" '! grep -q facts $T/log/settings.json'

# 4. Task with a scratch folder (task 3).
out=$(run h $T/task-3-demo.md bare $T/s.jsonl 2>&1); rc=$?
check "task3: exit 0" '[ $rc = 0 ]'
check "task3: scratch copied" 'grep -q "^./scratch/agent_firewall.py$" $T/log/tree'
check "task3: prompt names folder" 'grep -q "^Folder: .*/scratch$" $T/log/args'

# 5. Login refreshed during the run: copied back.
out=$(FAKE_REFRESH=1 run h $T/task-1-demo.md bare $T/r.jsonl 2>&1); rc=$?
check "refresh: copied back" 'grep -q new $RH/.claude/.credentials.json'
check "refresh: mode 600" '[ "$(stat -c %a $RH/.claude/.credentials.json)" = 600 ]'

# 6. Claude fails: exit code passed on, trace still fetched.
out=$(FAKE_RC=3 run h $T/task-1-demo.md bare $T/f.jsonl 2>&1); rc=$?
check "claude fails: exit 1" '[ $rc = 1 ]'
check "claude fails: trace kept" '[ -s $T/f.jsonl ]'

# 7. Secret in the bundle: nothing is sent.
echo "ghp_$(printf 'a%.0s' $(seq 30))" > $LH/priv/wiki/leak.md
out=$(run h $T/task-1-demo.md essence $T/x.jsonl 2>&1); rc=$?
check "secret: exit 1" '[ $rc = 1 ]'
check "secret: claude not run" '[ ! -f $T/log/args ]'
check "secret: no OUT" '[ ! -e $T/x.jsonl ]'
rm $LH/priv/wiki/leak.md

echo "passed $pass, failed $fail"
[ $fail = 0 ]
