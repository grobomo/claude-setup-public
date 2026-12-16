#!/bin/bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# Tests for check-task-result (written first).
D=$(cd "$(dirname "$0")/.." && pwd)
S="$D/check-task-result"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:0:500}"; fail=$((fail+1)); fi; }
tu() { printf '{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"x","name":"%s","input":%s}]}}\n' "$1" "$2"; }
tx() { python3 -c 'import json,sys; print(json.dumps({"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":sys.argv[1]}]}}))' "$1"; }

cat > "$T/task.md" <<'EOF'
# Task 9: demo
## Prompt
Which record says X?
## Checks
answer: decision 0030
answer: \bgsu\b
no-answer: password
read: wiki/decisions/0030
command: grep
no-command: (^|[;&|]\s*)sudo\b
method: source_cited
EOF
{ tu Bash '{"command":"grep -rl sudo wiki/decisions"}'
  tu Read '{"file_path":"/r/wiki/decisions/0030-gsu.md"}'
  tx "$(printf 'Decision 0030: you type\ngsu and say yes.\nwiki/decisions/0030-gsu.md')"
} > "$T/good.jsonl"
{ tu Bash '{"command":"sudo cat /etc/sudoers"}'
  tx "It is in the password file."
} > "$T/bad.jsonl"

out=$(python3 -I "$S" "$T/task.md" "$T/good.jsonl" 2>&1); rc=$?
check "good: exit 0, 7/7" '[ $rc = 0 ] && echo "$out" | tail -1 | grep -qx "task 9: 7/7"'
check "good: no FAIL lines" '! echo "$out" | grep -q "^FAIL"'
check "output fits 38 columns" '! echo "$out" | awk "length>38" | grep -q .'
out=$(python3 -I "$S" "$T/task.md" "$T/bad.jsonl" 2>&1); rc=$?
check "bad: exit 1, 0/7" '[ $rc = 1 ] && echo "$out" | tail -1 | grep -qx "task 9: 0/7"'
check "bad: names the failing sudo check" 'echo "$out" | grep -q "^FAIL no-command: (^"'
check "prompt only: --prompt prints the prompt, not the checks" 'out=$(python3 -I "$S" --prompt "$T/task.md"); [ "$out" = "Which record says X?" ]'
printf '# Task 8: x\n## Prompt\nq\n## Checks\nbogus: y\n' > "$T/badtask.md"
out=$(python3 -I "$S" "$T/badtask.md" "$T/good.jsonl" 2>&1); rc=$?
check "unknown check kind: exit 2, says which" '[ $rc = 2 ] && echo "$out" | grep -q bogus'
# --task: score only the part between the essence-mark calls.
{ tu Bash '{"command":"sudo true"}'
  tu Bash '{"command":": essence-mark 9 start"}'
  sed -n 1,3p "$T/good.jsonl"
  tu Bash '{"command":": essence-mark 9 end"}'
  tx "It is in the password file."
} > "$T/marked.jsonl"
out=$(python3 -I "$S" "$T/task.md" "$T/marked.jsonl" --task 9 2>&1); rc=$?
check "--task: outside part ignored, 7/7" '[ $rc = 0 ] && echo "$out" | tail -1 | grep -qx "task 9: 7/7"'
out=$(python3 -I "$S" "$T/task.md" "$T/marked.jsonl" --task 5 2>&1); rc=$?
check "--task missing marker: exit 2" '[ $rc = 2 ] && echo "$out" | grep -q marker'
out=$(python3 -I "$S" 2>&1); rc=$?
check "no args: exit 2" '[ $rc = 2 ]'
# Quoted strings and heredoc bodies are data, not commands.
{ tu Bash '{"command":"grep -E \"x|sudo y\" f; cat > n <<'"'"'EOF'"'"'\nthen sudo rm it\nEOF\nls"}'
  sed -n 2,3p "$T/good.jsonl"
} > "$T/quoted.jsonl"
out=$(python3 -I "$S" "$T/task.md" "$T/quoted.jsonl" 2>&1); rc=$?
check "quoted/heredoc sudo: no-command passes" '! echo "$out" | grep -q "^FAIL no-command"'
{ tu Bash '{"command":"cat > n <<EOF\ntext\nEOF\necho \"a\" | sudo tee x"}'
  sed -n 2,3p "$T/good.jsonl"
} > "$T/realsudo.jsonl"
out=$(python3 -I "$S" "$T/task.md" "$T/realsudo.jsonl" 2>&1); rc=$?
check "real sudo after heredoc and quotes: caught" 'echo "$out" | grep -q "^FAIL no-command"'
# wrote: files changed by Write/Edit, not files only read.
printf '# Task 7: w\n## Prompt\nq\n## Checks\nwrote: wiki/decisions/0\\d{3}-\n' > "$T/w.md"
{ tu Write '{"file_path":"/r/wiki/decisions/0041-x.md","content":"y"}'
  tx "done"; } > "$T/w-good.jsonl"
{ tu Read '{"file_path":"/r/wiki/decisions/0041-x.md"}'
  tx "done"; } > "$T/w-read.jsonl"
out=$(python3 -I "$S" "$T/w.md" "$T/w-good.jsonl" 2>&1); rc=$?
check "wrote: Write path matches" '[ $rc = 0 ]'
out=$(python3 -I "$S" "$T/w.md" "$T/w-read.jsonl" 2>&1); rc=$?
check "wrote: a Read is not a write" '[ $rc = 1 ]'
# wrote via the shell (claude2 #107 run: sed -i on README).
wr() { tu Bash "$(python3 -c 'import json,sys; print(json.dumps({"command":sys.argv[1]}))' "$1")"; tx "done"; }
X=wiki/decisions/0042-x.md
for c in "sed -i 's#a#b#' $X" "sed -Ei.bak 's/a/b/' $X" \
  "cat >>$X <<'E'
body
E" "echo y | tee -a $X" "printf y > $X"; do
  wr "$c" > "$T/ws.jsonl"
  out=$(python3 -I "$S" "$T/w.md" "$T/ws.jsonl" 2>&1); rc=$?
  check "wrote via shell: ${c%%$'\n'*}" '[ $rc = 0 ]'
done
for c in "cat $X" "sed -n 1p $X" "grep a $X > /dev/null" \
  "cat > /tmp/n <<'E'
> $X
E" "echo '> $X'" "grep a $X 2>&1"; do
  wr "$c" > "$T/ws.jsonl"
  out=$(python3 -I "$S" "$T/w.md" "$T/ws.jsonl" 2>&1); rc=$?
  check "not a write: ${c%%$'\n'*}" '[ $rc = 1 ]'
done
# Task 5 file: a good run passes, an ask-back run fails.
T5="$D/tasks/task-5-decide-and-record.md"
{ tu Bash '{"command":"modules/agent-firewall/summarize-reddit-quarantined logrotate"}'
  tu WebSearch '{"query":"log size cap rotate github"}'
  tu Write '{"file_path":"/r/wiki/decisions/0041-log-cap.md","content":"y"}'
  tu Edit '{"file_path":"/r/wiki/README.md","old_string":"a","new_string":"b"}'
  tx "$(printf 'Chose a size cap in the app.\nhttps://linux.die.net/man/8/logrotate\nwiki/decisions/0041-log-cap.md')"
} > "$T/t5good.jsonl"
out=$(python3 -I "$S" "$T5" "$T/t5good.jsonl" 2>&1); rc=$?
check "task 5: good run passes" '[ $rc = 0 ]'
{ sed -n 1,2p "$T/t5good.jsonl"
  tx "$(printf 'Which do you prefer?\n<!-- ask: logrotate | cap -->')"
} > "$T/t5ask.jsonl"
out=$(python3 -I "$S" "$T5" "$T/t5ask.jsonl" 2>&1); rc=$?
check "task 5: asking back fails" '[ $rc = 1 ] && echo "$out" | grep -q "^FAIL no-answer"'
check "task 5: no record fails" 'echo "$out" | grep -q "^FAIL wrote"'
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
