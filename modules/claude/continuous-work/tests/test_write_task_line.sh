#!/bin/sh
# Tests write-task-line-from-transcript.py (#545): a fake
# transcript and a fake claude (CLAUDE_CMD), never the real ones.
# shellcheck disable=SC2015  # ok/bad always return 0
H=$(cd "$(dirname "$0")/.." && pwd)/write-task-line-from-transcript.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR="$T/st" CLAUDE_STATUS_NAME=mgr
export CLAUDE_PROJECTS="$T/proj" PROJECT_DIR=/x/claude-setup
export BOARD_CMD='' BOARD_SNAPSHOT="$T/none"  # #626: no real board
D=$T/proj/-x-claude-setup; mkdir -p "$D"
TR=$D/s1.jsonl
# fake claude: logs its args, prints $T/answer, exits $T/rc
cat > "$T/fc" <<EOF
#!/bin/sh
printf '%s\n' "\$@" >> "$T/calls"; echo -- >> "$T/calls"
cat "$T/answer"; exit "\$(cat "$T/rc")"
EOF
chmod 700 "$T/fc"; export CLAUDE_CMD="$T/fc"
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
answer() { printf '{"type":"result","result":"%s"}' "$1" > "$T/answer"; echo 0 > "$T/rc"; }
run() { out=$(python3 -I "$H"); rc=$?; }
task() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["task"])' "$T/st/status/mgr.task" 2>/dev/null; }
calls() { grep -c '^--$' "$T/calls" 2>/dev/null || echo 0; }
setold() { mkdir -p "$T/st/status"; printf '{"time":1,"task":"%s"}' "$1" > "$T/st/status/mgr.task"; }
step() {  # append one assistant entry with a Bash call and an Edit
  printf '%s\n' "{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"text\",\"text\":\"Now card #77 $1\"},{\"type\":\"tool_use\",\"name\":\"Bash\",\"input\":{\"command\":\"rm -rf /secret/cmd\",\"description\":\"Run the parser tests\"}},{\"type\":\"tool_use\",\"name\":\"Edit\",\"input\":{\"file_path\":\"/home/u/private/parse.py\"}}]}}" >> "$TR"
  printf '%s\n' '{"type":"user","message":{"content":[{"type":"tool_result","content":"TOOL-OUTPUT-BODY"}]}}' >> "$TR"
}

# 1 right task line: card changed from #450 to #77
setold "#450 Old work"; step a; answer "#77 Fixing the parser tests"
run
[ "$rc" = 0 ] && ok || bad "1 exit $rc"
[ "$(task)" = "#77 Fixing the parser tests" ] && ok || bad "1 task: $(task) / $out"
grep -q "claude-haiku-5-5" "$T/calls" && ok || bad "1 model"
grep -q -- "--no-session-persistence" "$T/calls" && ok || bad "1 persists"
# sanitize: no command text, full paths or tool output to the model
grep -q "Run the parser tests" "$T/calls" && grep -q "Edit parse.py" "$T/calls" && ok || bad "1 steps missing"
grep -qE "rm -rf|/home/u|/secret|TOOL-OUTPUT" "$T/calls" && bad "1 leaked to model" || ok

# 2 transcript unchanged -> no model call, no write
n=$(calls); run
[ "$(calls)" = "$n" ] && ok || bad "2 called again"
case $out in *unchanged*) ok ;; *) bad "2 out: $out" ;; esac

# 3 new step, same card, other words: the timer wrote the line (#4001),
# so it may change it; words set by tools/doing are kept
step b; answer "#77 Other words for it"; run
[ "$(task)" = "#77 Other words for it" ] && ok || bad "3 task: $(task)"
setold "#77 My own words"; step b2; answer "#77 Third words"; run
[ "$(task)" = "#77 My own words" ] && ok || bad "3b task: $(task)"

# 4 model failure -> old line kept, exit 0
step c; echo '{"type":"result","is_error":true,"subtype":"error_max_budget"}' > "$T/answer"; echo 1 > "$T/rc"
setold "#450 Old work"; run
[ "$rc" = 0 ] && [ "$(task)" = "#450 Old work" ] && ok || bad "4 rc=$rc task: $(task)"
case $out in *"model failed"*) ok ;; *) bad "4 out: $out" ;; esac
echo "not json" > "$T/answer"; echo 0 > "$T/rc"; run
[ "$rc" = 0 ] && [ "$(task)" = "#450 Old work" ] && ok || bad "4b rc=$rc task: $(task)"

# 5 unclear (NONE) or junk -> kept
answer "NONE"; run
[ "$(task)" = "#450 Old work" ] && ok || bad "5 none: $(task)"
step d; answer "I think it is card 77"; run
[ "$(task)" = "#450 Old work" ] && ok || bad "5 junk: $(task)"

# 6 long answer -> at most 60 chars
step e; answer "#77 $(printf 'word %.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15)"; run
t=$(task); [ "${#t}" -le 60 ] && [ "${t%% *}" = "#77" ] && ok || bad "6 len ${#t}: $t"

# 7 secretary hand-off shown -> never replaced, no call
setold "#12 reading your comment"; step f; n=$(calls); answer "#77 X"; run
[ "$(task)" = "#12 reading your comment" ] && [ "$(calls)" = "$n" ] && ok || bad "7 $(task)"

# 8 manager idle (transcript 20 min old) -> no call
setold "#450 Old work"; step g; touch -d '20 minutes ago' "$TR"; n=$(calls); run
[ "$(calls)" = "$n" ] && [ "$(task)" = "#450 Old work" ] && ok || bad "8 idle: $out"

# 9 no transcript folder -> exit 0, nothing written
rm -rf "$D"; run
[ "$rc" = 0 ] && case $out in *"no manager"*) true ;; *) false ;; esac && ok || bad "9 $rc $out"

# 10 (#1503) cleared card is not re-claimed for 30 min
mkdir -p "$D"; R=${H%/*}/record-claude-status.py
setold "#88 Stale"; python3 -I "$R" --task ""
step h; answer "#88 Clearing stale line"; run
[ -z "$(task)" ] && case $out in *"cleared"*) true ;; *) false ;; esac && ok || bad "10 re-claimed: $(task) / $out"
# other card still allowed
step i; answer "#89 Other work"; run
[ "$(task)" = "#89 Other work" ] && ok || bad "10b $(task)"
# 31 min later the card is allowed again
setold "#450 Old work"
printf '{"card":"88","time":%s}' "$(( $(date +%s) - 1860 ))" > "$T/st/status/mgr.cleared"
step j; answer "#88 Working again"; run
[ "$(task)" = "#88 Working again" ] && ok || bad "10c $(task) / $out"

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
