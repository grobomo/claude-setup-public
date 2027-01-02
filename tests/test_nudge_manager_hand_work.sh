#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4683: the nudge hook adds context once per chore kind, never blocks;
# count-hand-chores counts nudges per day; no tool item asks for hand work.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
H=$R/modules/claude/manager-hand-work-guard/nudge-manager-hand-work.py
C=$R/tools/check-item-text-no-hand-work
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export NUDGE_DIR=$T/n
fail=0
ck() { if [ "$1" = ok ]; then echo "ok   $2"; else echo "FAIL $2"; fail=1; fi; }
hook() { # session command -> stdout, exit 0 required
  python3 -I -c 'import json,sys;print(json.dumps({"tool_name":"Bash","session_id":sys.argv[1],"tool_input":{"command":sys.argv[2]}}))' "$1" "$2" |
    python3 -I "$H"; }
o=$(hook s1 'gh run view 123 --log-failed | tail -50'); rc=$?
[ $rc = 0 ] && [[ $o == *additionalContext* && $o == *tools/delegate* ]] && ck ok "ci log nudged" || ck no "ci log nudged"
o=$(hook s1 'gh run view 9 --log'); [ -z "$o" ] && ck ok "same kind, same session: silent" || ck no "repeat silent"
o=$(hook s2 'gh run view 9 --log'); [[ $o == *additionalContext* ]] && ck ok "new session nudged" || ck no "new session"
o=$(hook s1 'grep -rn foo tools/board'); [[ $o == *additionalContext* ]] && ck ok "code search nudged" || ck no "code search"
o=$(hook s1 'gh pr comment 5 -F x'); [[ $o == *additionalContext* ]] && ck ok "pr text nudged" || ck no "pr text"
o=$(hook s3 'tools/secretary next'); [ -z "$o" ] && ck ok "secretary next: none" || ck no "secretary"
o=$(hook s3 'tools/delegate "x"; git status'); [ -z "$o" ] && ck ok "delegate: none" || ck no "delegate"
o=$(hook s3 'gh run list'); [ -z "$o" ] && ck ok "gh run list: none" || ck no "run list"
o=$(echo 'not json' | python3 -I "$H"); rc=$?; [ $rc = 0 ] && [ -z "$o" ] && ck ok "bad input fails open" || ck no "bad input"
[ "$(wc -l < "$NUDGE_DIR/nudges.log")" = 4 ] && ck ok "4 nudges logged" || ck no "log lines"
# counter
printf '2026-12-30T10:00:00+00:00 ci-log\n2026-12-31T10:00:00+00:00 ci-log\n2026-12-31T11:00:00+00:00 pr-text\n2026-12-01T10:00:00+00:00 ci-log\n' > "$T/nl"
mkdir "$T/p"
o=$("$R/tools/count-hand-chores" --dir "$T/p" --nudge-log "$T/nl" --now 2026-12-31T12:00:00+00:00 --hours 48)
grep -Eq '^2026-12-31 +nudge:ci-log +1$' <<<"$o" && grep -Eq '^2026-12-31 +nudge:pr-text +1$' <<<"$o" && grep -Eq '^2026-12-30 +nudge:ci-log +1$' <<<"$o" && ! grep -q 2026-12-01 <<<"$o" && ck ok "counter: nudges per day" || { ck no "counter"; echo "$o"; }
# item-text scanner
mkdir "$T/t"
cat > "$T/t/bad" <<'PY'
#!/usr/bin/env python3
def f(run):
    run("secretary", "add-local", "alert", "t", "PR 5 stuck. Take it over by hand.")
PY
cat > "$T/t/good" <<'PY'
#!/usr/bin/env python3
def f(run):
    run("secretary", "add-local", "alert", "t", "PR 5 stuck; a worker was asked to split it.")
    print("fix it by hand")
PY
"$C" "$T/t" >"$T/out"; [ $? = 1 ] && grep -q '^bad:' "$T/out" && ! grep -q '^good' "$T/out" && ck ok "scanner flags the bad item only" || ck no "scanner fixture"
printf 'bad\tx\n' > "$T/t/hand-work-item-text.allow"; rm "$T/t/good"
"$C" "$T/t" >/dev/null && ck ok "allowed file passes" || ck no "allow"
printf 'bad\tx\ngone\ty\n' > "$T/t/hand-work-item-text.allow"
"$C" "$T/t" | grep -q 'stale entry gone' && ck ok "stale allow entry fails" || ck no "stale"
# the current cap_item text is caught without the allow list
printf '' > "$T/empty.allow"
"$C" --allow "$T/empty.allow" "$R/tools" | grep -q 'route-cards-to-workers:.*needs a hand' && ck ok "cap_item text flagged (until sibling lands)" || ck no "cap_item flagged"
# the real tools/ is clean apart from the allow list
"$C" "$R/tools" && ck ok "tools/ clean (allow list)" || ck no "tools/"
echo "fail=$fail"; exit $fail
