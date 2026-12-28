#!/usr/bin/env bash
# #1206: tools/run-quickstart-blocks runs blocks in order, skips marked ones,
# fails on a failing block, and the real quickstart is parsed.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
R=$D/tools/run-quickstart-blocks
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
f=0
bad() { echo "FAIL $1"; f=1; }
printf '%s\n' '# t' '```' 'X=1' 'echo $X > a' '```' 'text' \
  '<!-- ci-skip: needs a VPS -->' '```' 'exit 9' '```' \
  '```' 'test "$(cat a)" = 1' 'rm a' '```' > "$T/ok.md"
out=$(bash "$R" "$T/ok.md" 2>&1) || bad "ok page failed: $out"
echo "$out" | grep -q 'SKIP block 2: needs a VPS' || bad "skip not reported"
echo "$out" | grep -q 'ok quickstart: 3 blocks' || bad "block count: $out"
printf '%s\n' '```' 'false' '```' '```' 'echo after > b' '```' > "$T/bad.md"
bash "$R" "$T/bad.md" >/dev/null 2>&1 && bad "failing block gave exit 0"
printf 'no blocks\n' > "$T/none.md"
bash "$R" "$T/none.md" >/dev/null 2>&1 && bad "page without blocks passed"
# the real page: both unreachable steps are marked, the rest is listed
l=$(bash "$R" --list) || bad "list failed"
# #3585: compare with the ci-skip lines in the page, not a fixed number
want=$(grep -c '^<!-- ci-skip: .* -->$' "$D/wiki/howto/customer-quickstart.md")
[ "$(echo "$l" | grep -c '^echo "SKIP')" = "$want" ] || bad "real page: want $want skips"
echo "$l" | grep -q 'ssh-keygen' || bad "real page: no ssh-keygen block"
# #3585: a file the blocks leave in HOME fails the run and is named
printf '%s\n' '```' 'echo hi > x' '```' > "$T/left.md"
out=$(bash "$R" "$T/left.md" 2>&1); rc=$?
[ $rc = 1 ] || bad "left-behind file: want exit 1, got $rc"
echo "$out" | grep -q 'left behind: x$' || bad "left-behind file x not named: $out"
printf '%s\n' '```' 'echo hi > x' '```' '```' 'rm x' '```' > "$T/gone.md"
bash "$R" "$T/gone.md" >/dev/null 2>&1 || bad "a later block removed x but run failed"
# #3585: npm writes a debug log under HOME unless npm_config_logs_max is 0; the runner sets it.
mkdir "$T/fakebin"
printf '%s\n' '#!/bin/sh' 'if [ "${npm_config_logs_max:-}" != 0 ]; then' \
  '  mkdir -p "$HOME/.npm/_logs"; echo log > "$HOME/.npm/_logs/x-debug-0.log"; fi' > "$T/fakebin/npm"
chmod +x "$T/fakebin/npm"
printf '%s\n' '```' 'npm view x' '```' > "$T/npm.md"
out=$(PATH=$T/fakebin:$PATH bash "$R" "$T/npm.md" 2>&1) || bad "npm page left a log: $out"
# the real page leaves nothing (needs the network: only when it is reachable).
# The runner itself gives blocks no terminal and empty-line stdin (#3585): ssh-keygen never waits.
if curl -fsS -m 5 -o /dev/null https://claude.ai/install.sh 2>/dev/null; then
  out=$(bash "$R" </dev/null 2>&1) || {
    # #3585: the cause first, one line each (the harness cuts a line at 200 chars)
    cause=$(echo "$out" | grep -E '^(left behind:|FAIL)' | sed 's/^/FAIL real page: /')
    if [ -n "$cause" ]; then echo "$cause"; f=1
    else bad "real page failed: $(echo "$out" | grep -v '^ok block' | tr "\n" " " | rev | cut -c1-150 | rev)"; fi
  }
fi
[ $f = 0 ] && echo "ok run-quickstart-blocks"
exit $f
