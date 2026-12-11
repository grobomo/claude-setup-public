#!/bin/bash
# Tests pack-essence-runs-for-local-user.sh (#107) on a fake HOME
# and repo: pack, unpack as if the second user, drive with a fake
# claude. No network, no real Claude.
# shellcheck disable=SC2016,SC2015,SC2034  # check() evals its quoted test
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:0:400}"; fail=$((fail+1)); fi; }

# Fake repo with this module, fake home with essence and a login.
H=$T/home; R=$H/claude-setup
P=$H/.claude/projects/$(echo "$R" | tr / -)
mkdir -p "$R/wiki" "$R/modules" "$P/memory" "$H/priv/wiki" "$T/bin"
cp -R "$D" "$R/modules/essence-tests"
echo page > "$R/wiki/README.md"
echo rules > "$H/.claude/CLAUDE.md"
echo '{"hooks":{}}' > "$H/.claude/settings.json"
echo memory > "$P/memory/m.md"
echo notes > "$H/priv/wiki/a.md"
echo '{"token":"t"}' > "$H/.claude/.credentials.json"
printf '# T\n## Prompt\nDo one.\n## Checks\nanswer: x\n' \
  > "$T/task-1-demo.md"
# fake claude: says whether the essence reached its HOME
cat > "$T/bin/claude" <<'E'
#!/bin/sh
[ -f "$HOME/.claude/CLAUDE.md" ] && echo essence-yes || echo essence-no
E
chmod +x "$T/bin/claude"
S=$R/modules/essence-tests/pack-essence-runs-for-local-user.sh
run() { HOME=$H PRIVATE_WIKI=$H/priv/wiki bash "$S" "$@"; }

out=$(run "$T/p.tar.xz" "$T/task-1-demo.md" 2>&1); rc=$?
check "P1 pack exits 0 and prints the hash" '[ $rc = 0 ] && [[ "$out" == *"p.tar.xz"* ]] && [[ "$out" =~ [0-9a-f]{64} ]]'
L=$(tar -tJf "$T/p.tar.xz" 2>/dev/null)
B=essence-pack/runs/task-1-demo
check "P2 bare and essence run dirs, driver, runner" '[[ "$L" == *"$B-bare/prompt.txt"* && "$L" == *"$B-essence/prompt.txt"* && "$L" == *drive-essence-runs.sh* && "$L" == *remote-run-claude-task.sh* ]]'
check "P3 only essence run has the bundle" '[[ "$L" == *"$B-essence/bundle/claude/CLAUDE.md"* && "$L" != *"$B-bare/bundle"* ]]'
check "P4 repo copy leaves out this module" '[[ "$L" == *"$B-bare/repo/wiki/README.md"* && "$L" != *"repo/modules/essence-tests"* ]]'

out=$(run "$T/p.tar.xz" "$T/task-1-demo.md" 2>&1); rc=$?
check "P5 existing OUT: exit 2" '[ $rc = 2 ]'
out=$(run 2>&1); rc=$?
check "P6 no args: exit 2" '[ $rc = 2 ]'
check "P7 output is xz" '[ "$(head -c6 "$T/p.tar.xz" | od -An -tx1 | tr -d " ")" = fd377a585a00 ]'
out=$(MAX_BYTES=100 run "$T/big.tar.xz" "$T/task-1-demo.md" 2>&1); rc=$?
check "P8 over MAX_BYTES: exit 1, no file" '[ $rc = 1 ] && [ ! -e "$T/big.tar.xz" ] && [[ "$out" == *"over 100"* ]]'

# Driver: unpack in a second home, run with the fake claude.
H2=$T/home2; mkdir -p "$H2/.claude"
cp "$H/.claude/.credentials.json" "$H2/.claude/"
tar -C "$H2" -xJf "$T/p.tar.xz"
out=$(HOME=$H2 PATH=$T/bin:$PATH sh "$H2/essence-pack/drive-essence-runs.sh" "$T/sh" 2>&1); rc=$?
check "D1 traces in SHARED, essence only where packed" 'grep -qx essence-no "$T/sh/task-1-demo-bare.jsonl" && grep -qx essence-yes "$T/sh/task-1-demo-essence.jsonl"'
check "D2 progress log ends with all done" '[ "$(tail -1 "$T/sh/progress.log" | cut -d" " -f2-)" = "all done" ] && grep -q "end task-1-demo-bare rc=0" "$T/sh/progress.log"'
check "D3 run dirs removed after each run" '[ -z "$(ls "$H2/essence-pack/runs")" ]'

# A secret in the essence: nothing packed, exit 1.
echo "ghp_abcdefghijklmnopqrstuvwxyz0123" > "$P/memory/leak.md"
out=$(run "$T/q.tar.xz" "$T/task-1-demo.md" 2>&1); rc=$?
check "S1 secret in bundle: exit 1, no tar" '[ $rc = 1 ] && [ ! -e "$T/q.tar.xz" ]'
[[ "$out" == *ghp_abc* ]] && { echo "FAIL  S2 secret printed"; fail=$((fail+1)); } || { echo "PASS  S2 secret not printed"; pass=$((pass+1)); }

echo "test_pack_essence_runs_for_local_user: passed $pass, failed $fail"
[ "$fail" = 0 ]
