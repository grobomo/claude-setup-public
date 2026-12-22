#!/bin/bash
# Offline tests for run-alarm-agent.py (#1180): fake gh, board, secretary,
# claude, usage-pace and find-ci-flake in a temp dir; no real cards.
# shellcheck disable=SC2016,SC2034  # eval strings; out read in them
D=$(cd "$(dirname "$0")/../../../.." && pwd)
S=${S:-"$D/modules/claude/alarm-agent/run-alarm-agent.py"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $out"; F=$((F+1)); fi; }
export REPO=o/board STATE_DIR=$T/state WIKI_DIR=$T/wiki AGENT_NOW=1800000000
export GH=$T/gh BOARD_CMD=$T/board SECRETARY_CMD=$T/sec USAGE_PACE_CMD=$T/pace
export FLAKE_CMD=$T/flake CLAUDE_BIN=$T/claude SCOPE_CMD=env ROUTE_LOG=$T/route.log
L=$T/state/alarm-agent/agent.log
mk() { printf '#!/bin/sh\n%s\n' "$2" >"$T/$1"; chmod +x "$T/$1"; }
reset() {
  rm -rf "$T/state" "$T/wiki" "$T"/*.log "$T"/*.calls "$T/stdin" "$T/body.copy" "$T/labels" "$T/answer" "$T/flakeout" "$T/open"
  mkdir -p "$T/state" "$T/wiki/lessons" "$T/wiki/howto"
  echo "stuck PRs: check the failing job first" >"$T/wiki/lessons/9-stuck-pr.md"
  echo "- STUCK PR (manager): fix runs used up." >"$T/wiki/howto/alarm-runbook.md"
  echo "ok weekly=10% elapsed=50%" >"$T/pacetext"
  python3 -c 'import json;print(json.dumps({"cause":"flaky test","title":"Fix stuck PR","plan":"Check the failing job log.","files":["tests/x.sh"]}))' >"$T/answer"
  echo head1 >"$T/head"
  printf '[{"name":"unit","bucket":"fail","link":"x/runs/77/job/1"}]' >"$T/checks"
  : >"$T/route.log"
}
mk gh 'echo "$@" >>'"$T"'/gh.log
case "$1 $2" in
 "pr view") cat '"$T"'/head ;;
 "pr checks") cat '"$T"'/checks ;;
 "issue view") cat '"$T"'/labels 2>/dev/null ;;
esac'
mk board 'echo "$@" >>'"$T"'/board.log
case "$1" in
 add) cp "$5" '"$T"'/body.copy; echo "#900" ;;
 is-open) [ -e '"$T"'/open ] ;;
esac'
mk sec 'echo "$@" >>'"$T"'/sec.log
[ -e '"$T"'/sec.refuse ] && { echo "refused: GATEMARK" >&2; exit 2; }; exit 0'
mk pace 'cat '"$T"'/pacetext'
mk flake 'cat '"$T"'/flakeout 2>/dev/null; exit 0'
mk claude 'cat >'"$T"'/stdin; echo x >>'"$T"'/claude.calls
python3 -c "import json;print(json.dumps({\"is_error\":False,\"result\":open(\"'"$T"'/answer\").read()}))"'
inbox() { printf '{"key": "%s", "first": 1, "msg": "m"}\n' "$1" >>"$STATE_DIR/alarm-inbox.jsonl"; }
KEY='worker:claude2 STUCK PR: #700 PR #55 still needs a fix'
go() { out=$(python3 -I "$S" 2>&1); }
has() { grep -q -- "$2" "$T/$1" 2>/dev/null; }
n() { wc -l <"$T/$1" 2>/dev/null || echo 0; }
ev() { grep -c "\"event\": \"$1\"" "$L"; }

reset; inbox "$KEY"; touch "$STATE_DIR/STOP-ALL"; go
chk "STOP-ALL: held, no model call" '[ "$(ev held)" = 1 ] && [ ! -e $T/claude.calls ]'
reset; inbox "$KEY"; echo "lean weekly=85%" >"$T/pacetext"; go
chk "pace not ok: held" '[ "$(ev held)" = 1 ] && [ ! -e $T/claude.calls ]'
reset; inbox "$KEY"; echo "$AGENT_NOW" | awk '{print $1+500}' >"$STATE_DIR/usage-pause-until"; go
chk "usage pause: held" '[ "$(ev held)" = 1 ]'
reset; inbox "$KEY"; echo '{"problems": {"manager:down": "x"}}' >"$STATE_DIR/watchdog.json"; go
chk "L4-only key active: held, inbox kept" '[ "$(ev held)" = 1 ] && [ ! -e $STATE_DIR/alarm-agent/offset ]'

reset; inbox "$KEY"; go
chk "dry run: would_file logged" '[ "$(ev would_file)" = 1 ]'
chk "dry run: no board, no secretary" '[ ! -e $T/board.log ] && [ ! -e $T/sec.log ]'
chk "dry run: model called once" '[ "$(n claude.calls)" = 1 ]'
chk "wiki search: lesson file in prompt" 'has stdin "lessons/9-stuck-pr.md"'
chk "runbook row in prompt" 'has stdin "fix runs used up"'
go
chk "second run: inbox line not redone" '[ "$(n claude.calls)" = 1 ]'

reset; echo "keep your plans short" >"$T/wiki/lessons/8-other.md"
inbox 'worker:claude2 HUNG: #701'; go
chk "no wiki match: section empty" 'has stdin "wiki matches:" && ! has stdin "lessons/"'
reset; printf '{"why":"it was the cache"}\n' >"$T/c.jsonl"; mkdir -p "$STATE_DIR/alarm-agent"; cp "$T/c.jsonl" "$STATE_DIR/alarm-agent/corrections.jsonl"
inbox "$KEY"; go
chk "corrections in prompt" 'has stdin "it was the cache"'

reset; inbox "$KEY after 3 fix runs"; inbox "$KEY after 4 fix runs"; go
chk "counts differ, one key: one model call" '[ "$(n claude.calls)" = 1 ] && [ "$(ev skipped)" = 1 ]'

export ALARM_AGENT_FILE=1
reset; inbox "$KEY"; go
chk "live: one card with 3 labels" '[ "$(n board.log)" = 1 ] && has board.log "worker-ok" && has board.log "alarm" && has board.log "P1"'
chk "card body: fixed Plan, L2 check, key marker" 'has body.copy "^Plan: fix alarm" && has body.copy "L2 check: wrong: WHY" && has body.copy "alarm-key: worker:claude2"'
chk "comment: L2 dispatch, wrapped data" 'has sec.log "say --no-ask --as L2 dispatch o/board#900 Brief: alarm key: " && has sec.log "^My reading, I think: <untrusted-data"'
chk "brief carries its own Evidence part, kept file exists (#2165)" 'has sec.log "Evidence: .*kept-output/alarm-" && [ -n "$(ls $STATE_DIR/kept-output/alarm-*.txt 2>/dev/null)" ]'
chk "handoff file has key -> card" 'python3 -c "import json,sys;sys.exit(json.load(open(sys.argv[1])).get(sys.argv[2])!=900)" $STATE_DIR/alarm-handoffs.json "$(python3 -c "print(\"$KEY\")")"'
touch "$T/open"; inbox 'worker:claude2 STUCK PR: #700 PR #55 still needs a fix'
export AGENT_NOW=1800200000; go
chk "repeat key: comment, no 2nd card" '[ "$(n board.log)" = 2 ] && has sec.log "alarm is back"'
chk "alarm is back uses the exempt L4 service voice (#2165)" 'has sec.log "as L4 service o/board#900 alarm is back"'
export AGENT_NOW=1800000000

reset; for i in 1 2 3 4; do inbox "worker:claude2 HUNG: #70$i"; done; go
chk "cap 3: three cards, 4th to L4" '[ "$(grep -c "^add" $T/board.log)" = 3 ] && [ "$(ev l4)" = 1 ] && has sec.log "add-local alert"'
reset; echo alarm >"$T/labels"; inbox "$KEY"; go
chk "self-reference: L4, no card, no model" '[ "$(ev l4)" = 1 ] && [ ! -e $T/board.log ] && [ ! -e $T/claude.calls ]'

reset; echo "likely flake: PR 56, run x" >"$T/flakeout"; inbox "$KEY"; go
chk "flake: one rerun, no card, no model" 'has gh.log "run rerun 77 --failed" && [ ! -e $T/board.log ] && [ ! -e $T/claude.calls ]'
inbox 'worker:claude2 STUCK PR: #701 PR #55 still needs a fix'; go
chk "same PR and head: no second rerun" '[ "$(grep -c "run rerun" $T/gh.log)" = 1 ] && [ "$(ev rerun_done)" = 1 ]'
echo head2 >"$T/head"; inbox 'worker:claude2 STUCK PR: #702 PR #55 still needs a fix'; go
chk "new head: rerun again" '[ "$(grep -c "run rerun" $T/gh.log)" = 2 ]'
reset; inbox "$KEY"; go
chk "no flake match: card filed" '[ "$(grep -c "^add" $T/board.log)" = 1 ] && ! has gh.log "run rerun"'

reset; python3 -c 'import json;print(json.dumps({"cause":"c","title":"t","plan":"use token ghp_"+"a"*36,"files":[]}))' >"$T/answer"
inbox "$KEY"; go
chk "secret in L2 output: L4, no card" '[ "$(ev l4)" = 1 ] && [ ! -e $T/board.log ]'
reset; python3 -c 'import json;print(json.dumps({"cause":"c","title":"t","plan":"edit tools/self-merge-pr","files":[]}))' >"$T/answer"
inbox "$KEY"; go
chk "protected path in L2 output: L4" '[ "$(ev l4)" = 1 ] && [ ! -e $T/board.log ]'
reset; python3 -c 'import json;print(json.dumps({"cause":"c","title":"t","plan":"run sudo systemctl restart x","files":[]}))' >"$T/answer"
inbox "$KEY"; go
chk "sudo in L2 output: L4" '[ "$(ev l4)" = 1 ] && [ ! -e $T/board.log ]'
reset; python3 -c 'import json;print(json.dumps({"cause":"c","title":"t","plan":"see http://x.example/y","files":[]}))' >"$T/answer"
inbox "$KEY"; go
chk "URL in L2 output: L4" '[ "$(ev l4)" = 1 ] && [ ! -e $T/board.log ]'
reset; inbox 'manager:down for 3 min'; go
chk "non-allowlisted key in inbox: skipped" '[ "$(ev skipped)" = 1 ] && [ ! -e $T/claude.calls ]'

# #1560: tier P merge then alarm -> one revert card
inboxf() { printf '{"key": "%s", "first": %s, "msg": "m"}\n' "$1" "$2" >>"$STATE_DIR/alarm-inbox.jsonl"; }
merged() { printf '{"t": %s, "pr": 77, "sha": "abc1234"}\n' "$1" >"$STATE_DIR/tier-p-merges.jsonl"; }
reset; merged $((AGENT_NOW-1800)); inboxf "$KEY" $((AGENT_NOW-60)); go
chk "tier P merge 30 min before alarm: revert card" '[ "$(ev revert_card)" = 1 ] && grep -q "Queued" $T/board.log && has board.log worker-ok'
chk "revert body names merge SHA, PR and alarm key" 'grep -q abc1234 $STATE_DIR/alarm-agent/revert-body.tmp && grep -q "PR #77" $STATE_DIR/alarm-agent/revert-body.tmp && grep -q "STUCK PR" $STATE_DIR/alarm-agent/revert-body.tmp'
inboxf "$KEY" $((AGENT_NOW-60)); go
chk "same merge, second alarm: no second revert card" '[ "$(ev revert_card)" = 1 ]'
reset; inboxf "$KEY" $((AGENT_NOW-60)); go
chk "alarm, no tier P merge: no revert card" '[ "$(ev revert_card)" = 0 ]'
reset; merged $((AGENT_NOW-7200)); inboxf "$KEY" $((AGENT_NOW-60)); go
chk "alarm 2 h after the merge: no revert card" '[ "$(ev revert_card)" = 0 ]'
reset; merged $((AGENT_NOW+600)); inboxf "$KEY" $((AGENT_NOW-60)); go
chk "merge AFTER the alarm: no revert card" '[ "$(ev revert_card)" = 0 ]'
reset; merged $((AGENT_NOW-1800)); inboxf "$KEY" $((AGENT_NOW-60)); ALARM_AGENT_FILE=0 go
chk "dry run: logged, no card" '[ "$(ev would_revert)" = 1 ] && [ ! -e $T/board.log ]'
reset; python3 -c 'import json;print(json.dumps({"cause":"c","title":"t","plan":"edit tools/route-prs","files":[]}))' >"$T/answer"
inbox "$KEY"; go
chk "tier P path in L2 plan is allowed (0134)" '[ "$(ev l4)" = 0 ] && [ "$(ev filed)" = 1 ]'

# #2165: a refused brief is logged with its text, not dropped
reset; touch "$T/sec.refuse"; inbox "$KEY"; go
chk "refused brief: say_refused logged with err and text" '[ "$(ev say_refused)" = 1 ] && grep say_refused "$L" | grep -q "GATEMARK" && grep say_refused "$L" | grep -q "Brief: "'
rm -f "$T/sec.refuse"

# #2178: the Evidence file holds what L2 was given, not its answer.
# Fake gate: each line before "My reading, I think:" must be in the file.
cat >"$T/gate.py" <<'PY'
import re, sys
t = open(sys.argv[1]).read()
m = re.search(r"Evidence: (\S+)", t)
ev = open(m.group(1)).read() if m else ""
bad = []
for ln in t.split("My reading, I think:")[0].splitlines():
    ln = re.sub(r"^Brief: ", "", ln).strip()
    if ln and ln not in ev:
        bad.append(ln)
if bad:
    print("evidence says no: " + "; ".join(bad), file=sys.stderr)
    sys.exit(2)
PY
mk sec 'echo "$@" >>'"$T"'/sec.log
for a; do last=$a; done
printf "%s" "$last" >'"$T"'/brief.copy
python3 -I '"$T"'/gate.py '"$T"'/brief.copy; exit $?'
reset; inbox "$KEY"; go
EV=$(ls "$STATE_DIR"/kept-output/alarm-*.txt | head -1)
chk "gate passes: brief quotes an input line" '[ "$(ev filed)" = 1 ] && [ "$(ev say_refused)" = 0 ]'
chk "evidence file has the inputs (key, runbook, log)" 'grep -q "^alarm key: worker:claude2" "$EV" && grep -q "fix runs used up" "$EV"'
chk "evidence file holds no model output" '! grep -q "flaky test\|Check the failing job log\|tests/x.sh" "$EV"'
chk "brief puts the cause under My reading, I think:" 'tr "\n" " " <"$T/brief.copy" | grep -q "My reading, I think: .*flaky test"'
printf 'Brief: alarm key: made up\nMy reading, I think: x\nEvidence: %s\n' "$EV" >"$T/bad.copy"
chk "gate refuses a line the inputs cannot back" '! python3 -I "$T/gate.py" "$T/bad.copy" 2>/dev/null'
printf 'Brief: Cause: flaky test\nEvidence: %s\n' "$EV" >"$T/bad2.copy"
chk "gate refuses a model cause stated as fact" '! python3 -I "$T/gate.py" "$T/bad2.copy" 2>/dev/null'

echo "$P passed, $F failed"; [ "$F" = 0 ]
