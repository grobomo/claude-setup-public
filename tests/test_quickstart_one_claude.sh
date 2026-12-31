#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4350 (of #1199): step 11 retires the step 8 Claude Code copy so the
# signed step 10 package (/usr/bin/claude) is the only one.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
f=0
bad() { echo "FAIL $1"; f=1; }
s10=$(grep -n '^### Step 10:' "$Q" | head -1 | cut -d: -f1)
s11=$(grep -n '^### Step 11:' "$Q" | head -1 | cut -d: -f1)
[ -n "$s11" ] || { echo "FAIL no Step 11"; exit 1; }
[ -n "$s10" ] && [ "$s11" -gt "$s10" ] || bad "Step 11 is not after Step 10"
b=$(awk '/^### Step 11:/{k=1;next} /^##/{k=0} k' "$Q")
printf '%s\n' "$b" | grep -qx 'rm -rf ~/.local/bin/claude' || bad "no rm box for ~/.local/bin/claude"
printf '%s\n' "$b" | grep -qx 'rm -rf ~/.local/share/claude' || bad "no rm box for ~/.local/share/claude"
printf '%s\n' "$b" | grep -qx 'command -v claude' || bad "no command -v claude box"
h=$(printf '%s\n' "$b" | grep -nx 'hash -r' | head -1 | cut -d: -f1)
c=$(printf '%s\n' "$b" | grep -nx 'command -v claude' | head -1 | cut -d: -f1)
[ -n "$h" ] && [ -n "$c" ] && [ "$h" -lt "$c" ] || bad "no hash -r box before command -v claude (the shell keeps the removed path)"
printf '%s\n' "$b" | grep -q '^You should see:.*/usr/bin/claude' || bad "You should see does not name /usr/bin/claude"
printf '%s\n' "$b" | grep -q '^Undo:.*step 8' || bad "no Undo naming step 8"
printf '%s\n' "$b" | grep -q '/exit' || bad "no /exit"
grep -q 'the `/exit` in step 11' "$Q" || bad "typed list lacks the step 11 /exit"
[ $f = 0 ] && echo "ok quickstart step 11 keeps one Claude Code"
exit $f
