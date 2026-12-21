#!/bin/sh
# #1858: board switch new -> writer exits 0, writes nothing;
# old or no switch file -> old behaviour (writes the line).
# shellcheck disable=SC2015  # ok/bad always return 0
H=$(cd "$(dirname "$0")/.." && pwd)/write-task-line-from-transcript.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR="$T/st" CLAUDE_STATUS_NAME=mgr
export CLAUDE_PROJECTS="$T/proj" PROJECT_DIR=/x/claude-setup
export BOARD_CMD='' BOARD_SNAPSHOT="$T/none" CUTOVER_STATE="$T/cs"
D=$T/proj/-x-claude-setup; mkdir -p "$D" "$T/st/status"
cat > "$T/fc" <<X
#!/bin/sh
echo call >> "$T/calls"
printf '{"type":"result","result":"#77 Fixing it"}'
X
chmod 700 "$T/fc"; export CLAUDE_CMD="$T/fc"
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
reset() {
  rm -rf "$T/st" "$T/calls"; mkdir -p "$T/st/status"
  printf '{"time":1,"task":"#450 Old"}' > "$T/st/status/mgr.task"
  printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"text","text":"card #77"}]}}' >> "$D/s1.jsonl"
}
sum() { find "$T/st" -type f -exec cksum {} + | sort; }
run() { out=$(python3 -I "$H"); rc=$?; }
task() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["task"])' "$T/st/status/mgr.task"; }

# 1 switch new: exit 0, no state file changes, no model call
reset; mkdir -p "$T/cs/cutover"; echo new > "$T/cs/cutover/board"
b=$(sum); run
[ "$rc" = 0 ] && ok || bad "1 rc $rc"
[ "$(sum)" = "$b" ] && ok || bad "1 files changed: $out"
[ -e "$T/calls" ] && bad "1 model called" || ok
# 2 retired counts as new
reset; echo retired > "$T/cs/cutover/board"; b=$(sum); run
[ "$rc" = 0 ] && [ "$(sum)" = "$b" ] && ok || bad "2 retired: $out"
# 3 old: line written as before
reset; echo old > "$T/cs/cutover/board"; run
[ "$rc" = 0 ] && [ "$(task)" = "#77 Fixing it" ] && ok || bad "3 old: $(task) / $out"
# 4 no switch file: same as old
reset; rm -rf "$T/cs"; run
[ "$(task)" = "#77 Fixing it" ] && ok || bad "4 none: $(task) / $out"
echo "task-line switch: $pass passed, $fail failed"
[ "$fail" = 0 ]
