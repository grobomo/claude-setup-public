#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# Tests for `approval-queue queue-ask` (#495): ONE ask for the whole
# queue. Fake gh keeps issues and comments in files (stateful), fake
# board prints the Pending-approval list from a file. No network.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=$D/tools/approval-queue
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "     out: ${out:-}"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
# fake gh api: read-only; --paginate prints one JSON array per page of 100
import json, os, sys
a = sys.argv[2:]; S = os.environ["GHSTATE"]
if sys.argv[1:3] == ["pr", "list"]:  # #2219: no open retire PR
    print("[]"); sys.exit(0)
if sys.argv[1:3] == ["pr", "create"]:  # #2040: the retire PR
    open(f"{S}/prs", "a").write(" ".join(sys.argv[1:]).replace("\n", " ") + "\n"); print("https://example.invalid/pr/1"); sys.exit(0)
def load(f, d):
    try: return json.load(open(f"{S}/{f}"))
    except OSError: return d
path = [x for x in a if x != "--paginate"][0]; pg = "--paginate" in a
if "POST" in a: sys.exit("fake gh: raw POST not allowed (use secretary/board)")
def out(v):
    if not pg: print(json.dumps(v)); return
    for i in range(0, max(len(v), 1), 100): print(json.dumps(v[i:i+100]))
if path.startswith("repos/o/r/issues?"):
    out(load("issues", []))
elif path.endswith("/comments?per_page=100"):
    if not pg: sys.exit("fake gh: comments read must --paginate")
    out(load("comments", {}).get(path.split("/")[4], []))
else:
    sys.exit("fake gh: " + path)
G
chmod +x "$T/gh"; mkdir "$T/st"
cat > "$T/secretary" <<'G'
#!/usr/bin/env python3
# fake secretary say OWNER/NAME#N -F FILE: tags [L4 claude], keeps comments
import json, os, sys
a = sys.argv[1:]; S = os.environ["GHSTATE"]
if a[0] == "add-local":  # #683: run-queue-ask.sh alert -> one line
    if os.environ.get("ALERT_FAILS"): sys.exit(1)
    open(f"{S}/alerts", "a").write(a[1] + " " + a[2] + "\n"); sys.exit(0)
if a[:2] == ["say", "--as"]: a = ["say"] + a[3:]  # #1823 service voice
if a[1] == "--no-ask":  # card note (#652): keep it, no comment
    open(f"{S}/notes", "a").write(" ".join(a[2:]).replace("\n", " ") + "\n"); sys.exit(0)
assert a[0] == "say" and a[2] == "-F", a
if os.environ.get("REFUSE"): sys.exit("secretary: " + os.environ["REFUSE"])
n = a[1].split("#")[1]
try: com = json.load(open(f"{S}/comments"))
except OSError: com = {}
com.setdefault(n, []).append({"body": "[L4 claude] " + open(a[3]).read()})
json.dump(com, open(f"{S}/comments", "w")); print("queued")
G
chmod +x "$T/secretary"
R=$T/repo; mkdir -p "$R/wiki/queue"
printf '# TOTP\n/bin/true x\n' > "$R/wiki/queue/10.steps"
# #550: card 20 has a deploy request; 21 and 30 have neither -> "you"
printf '[{"kind":"deploy-fleet","tags":"claude_ro","card":20}]\n' > "$R/wiki/queue/deploy-requests.json"
printf '%s\n' /bin/true > "$R/wiki/queue/allowlist.txt"
g() { git -C "$R" -c user.name=t -c user.email=t@x "$@"; }
# a real bare origin: queue-ask now builds the plan (fetch + ls-remote)
git init -q --bare "$T/origin.git"
g init -q -b main && g remote add origin "$T/origin.git"
g add -A && g commit -qm b && g push -q origin HEAD:main && g fetch -q
cat > "$T/board" <<'B'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]; S = os.environ["GHSTATE"]; L = os.environ["LISTFILE"]
if a[0] == "list": sys.stdout.write(open(L).read())
elif a[0] == "add":
    try: v = json.load(open(f"{S}/issues"))
    except OSError: v = []
    v.append({"number": 900 + len(v), "title": a[2]})
    json.dump(v, open(f"{S}/issues", "w")); print(f"Queued: #{900+len(v)-1} {a[2]}")
elif a[0] == "move":  # #652: log it, card leaves the Pending list
    open(f"{S}/moves", "a").write(f"{a[1]} {a[2]}\n")
    if os.environ.get("MOVE_FAILS"): sys.exit(1)
    keep = [l for l in open(L) if not l.startswith(f"#{a[1]} ")]
    open(L, "w").writelines(keep)
else: sys.exit(1)
B
chmod +x "$T/board"
export APPROVAL_QUEUE_TEST=1 REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board GH=$T/gh SECRETARY_CMD=$T/secretary LISTFILE=$T/list GHSTATE=$T/st REPO=o/r PLANS_DIR=$T/plans
printf '%s\n' '#10 [Pending approval] TOTP install {x}' '#20 [Pending approval] Deploy fleet tags' > "$T/list"
n_comments() { python3 -I -c 'import json,sys; print(sum(len(v) for v in json.load(open(sys.argv[1])).values()))' "$T/st/comments" 2>/dev/null || echo 0; }
last() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["900"][-1]["body"])' "$T/st/comments"; }

# empty queue and no issue: nothing created
printf '' > "$T/list"; out=$($Q queue-ask 2>&1)
t "1 empty queue, no issue: nothing created" '[ ! -e "$T/st/issues" ] && [ "$(n_comments)" = 0 ]'

printf '%s\n' '#10 [Pending approval] TOTP install {x}' '#20 [Pending approval] Deploy fleet tags' > "$T/list"
out=$($Q queue-ask --run https://example.invalid/run/1 2>&1)
t "2 2 cards -> issue created, ONE comment" '[ "$(n_comments)" = 1 ] && [ "$(grep -o "\"title\"" "$T/st/issues" | wc -l)" = 1 ]'
body=$(last); : "$body"
t "3 counts gsu: 1, deploy: 1, you: 0" '[[ $body == *"gsu: 1, deploy: 1, you: 0"* ]]'
t "4 lists both cards tagged, run link, ask marker" '[[ $body == *"#10 gsu: TOTP install"* ]] && [[ $body == *"#20 deploy: Deploy"* ]] && [[ $body == *$'"'"'Run:\nhttps://example.invalid/run/1'"'"'* ]] && [[ $body == *"<!-- ask: gsu done|hold -->"* ]]'
t "4b ask carries the approval kind marker, before the ask (#582)" '[[ $body == *"<!-- ask-kind: approval -->"*"<!-- ask: gsu done|hold -->"* ]]'
t "5 card list lines at most 38 cols" '! sed -n "/^\`\`\`text/,/^\`\`\`$/p" <<<"$body" | awk "length>38" | grep -q .'

out=$($Q queue-ask --run https://example.invalid/run/1 2>&1)
t "6 re-run, no change: no new comment" '[ "$(n_comments)" = 1 ] && [[ $out == *"no change"* ]]'
out=$($Q queue-ask --run https://example.invalid/run/1 2>&1)
t "7 third run: still one comment, one issue" '[ "$(n_comments)" = 1 ] && [ "$(grep -o "\"title\"" "$T/st/issues" | wc -l)" = 1 ]'

printf '%s\n' '#10 [Pending approval] TOTP install' '#20 [Pending approval] Deploy fleet tags' '#21 [Pending approval] Another deploy' > "$T/list"
out=$($Q queue-ask --run https://example.invalid/run/1 2>&1)
t "8 a card added: one NEW ask (2 comments), you: 1" '[ "$(n_comments)" = 2 ] && [[ $(last) == *"gsu: 1, deploy: 1, you: 1"* ]]'
body=$(last); : "$body"
t "8b you card: tagged, and 'see #21' outside the code block" '[[ $body == *"#21 you: Another deploy"* ]] && sed "/^\`\`\`text/,/^\`\`\`$/d" <<<"$body" | grep -qx -- "- see #21" && ! grep -q -- "- see #20" <<<"$body"'
# every line 38 cols, except the run URL and HTML markers (#550)
printf '%s\n' '#30 [Pending approval] A very long card title that goes on and on' >> "$T/list"
out=$($Q queue-ask --run https://example.invalid/run/1 2>&1); body=$(last); : "$body"
t "8c whole ask text: every line at most 38 cols" '[[ $body == *"you: 2"* ]] && ! grep -v "^https://\|^<!--" <<<"${body#\[L4 claude\] }" | awk "length>38" | grep -q .'

# #1176: gsu buttons only when a gsu card waits
printf '%s\n' '#21 [Pending approval] Another deploy' '#30 [Pending approval] A you card' > "$T/list"
out=$($Q queue-ask 2>&1); body=$(last); : "$body"
t "8d you-only queue: no ask marker, no kind marker, info line last (#1176)" '[ "$(n_comments)" = 4 ] && [[ $body == *"gsu: 0, deploy: 0, you: 2"* ]] && [[ $body != *"<!-- ask"* ]] && [[ $body == *"Nothing to run with gsu: each card has its own step."*"<!-- queue-ask:"* ]]'
printf '%s\n' '#20 [Pending approval] Deploy fleet tags' > "$T/list"
out=$($Q queue-ask 2>&1); body=$(last); : "$body"
t "8e deploy-only queue: no ask marker, deploy line kept (#1176)" '[ "$(n_comments)" = 5 ] && [[ $body == *"gsu: 0, deploy: 1, you: 0"* ]] && [[ $body != *"<!-- ask"* ]] && [[ $body == *"One deploy tap does the deploy ones."* ]] && [[ $body != *"Nothing to run"* ]]'
printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"
out=$($Q queue-ask 2>&1); body=$(last); : "$body"
t "8f one gsu card: ask marker present, no info line (#1176)" '[ "$(n_comments)" = 6 ] && [[ $body == *"<!-- ask: gsu done|hold -->"* ]] && [[ $body != *"Nothing to run"* ]]'

printf '' > "$T/list"; out=$($Q queue-ask 2>&1)
t "9 queue empty: ask withdrawn (no ask marker)" '[ "$(n_comments)" = 7 ] && [[ $(last) == *withdrawn* ]] && [[ $(last) != *"<!-- ask:"* ]]'
out=$($Q queue-ask 2>&1)
t "10 still empty: no new comment" '[ "$(n_comments)" = 7 ]'

printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"; out=$($Q queue-ask 2>&1)
t "11 queue refills after withdraw: new ask" '[ "$(n_comments)" = 8 ] && [[ $(last) == *"<!-- ask:"* ]]'

# other issue with a similar title is not used (exact title)
python3 -I -c 'import json,sys; f=sys.argv[1]; v=json.load(open(f)); v[0]["title"]="Approval queue 2"; json.dump(v,open(f,"w"))' "$T/st/issues"
out=$($Q queue-ask 2>&1)
t "12 exact title only: a new issue is made" '[ "$(grep -o "\"title\"" "$T/st/issues" | wc -l)" = 2 ]'

# >100 comments: the newest mark is still found (paging), no re-post
python3 -I -c 'import json,sys; f=sys.argv[1]; v=json.load(open(f)); k=sorted(v)[-1]; v[k]=[{"body":"chatter"}]*150+v[k]+[{"body":"chatter"}]*120; json.dump(v,open(f,"w"))' "$T/st/comments"
before=$(n_comments); out=$($Q queue-ask 2>&1)
t "13 over 100 comments: mark found, no re-post" '[ "$(n_comments)" = "$before" ] && [[ $out == *"no change"* ]]'


# --- #576: the plan is staged before the ask, its hash is in the ask
PF=$T/plans/450-approval-queue.md
printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"
rm -rf "$T/plans" "$T/st"; mkdir "$T/st"
out=$($Q queue-ask 2>&1); body=$(last); : "$body"
ph=$(sha256sum "$PF" | cut -c1-16)
t "14 ask posted: staged plan exists, hash in the ask" '[ -s "$PF" ] && grep -q "^## #10 " "$PF" && [[ $body == *"Plan sha256: $ph"* ]]'
t "15 no tmp files left in plans dir" '[ "$(ls "$T/plans")" = 450-approval-queue.md ]'
t "16 same cards again: no change, plan untouched" 'cp "$PF" "$T/before"; out=$($Q queue-ask 2>&1); [[ $out == *"no change"* ]] && cmp -s "$PF" "$T/before"'
# cards changed: staged plan replaced together with the new ask
printf '%s\n' '#10 [Pending approval] TOTP install' '#11 [Pending approval] Second' > "$T/list"
printf '# Second\n/bin/true y\n' > "$R/wiki/queue/11.steps"
g add -A && g commit -qm c && g push -q origin HEAD:main && g fetch -q
n=$(n_comments); out=$($Q queue-ask 2>&1); body=$(last); : "$body"
ph=$(sha256sum "$PF" | cut -c1-16)
t "17 cards changed: plan replaced, new ask has new hash" '[ "$(n_comments)" = $((n+1)) ] && grep -q "^## #11 " "$PF" && [[ $body == *"Plan sha256: $ph"* ]]'
# #1323: the staged text already ran in a gsu window -> no "run gsu" ask
mkdir -p "$T/gl/w1"; printf '\n=== stacked plan: %s ===\n' "${PF##*/}" > "$T/gl/w1/plan.md"; cat "$PF" >> "$T/gl/w1/plan.md"
out=$(ROOT_LOG=$T/gl $Q ask "$PF" 2>&1); rc=$?
t "17b used plan (#1323): ask refused, names the window" '[ $rc -eq 1 ] && [[ $out == *"already ran (window w1)"* ]]'
out=$(ROOT_LOG=$T/gl-none $Q ask "$PF" 2>&1); rc=$?
t "17c fresh plan: ask printed" '[ $rc -eq 0 ] && [[ $out == *"Plan sha256"* ]]'
printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"; ROOT_LOG=$T/gl $Q queue-ask >/dev/null 2>&1
printf '%s\n' '#10 [Pending approval] TOTP install' '#11 [Pending approval] Second' > "$T/list"
n=$(n_comments); out=$(ROOT_LOG=$T/gl $Q queue-ask 2>&1); rc=$?
body=$(last); : "$body"
t "17d queue-ask, plan already ran: exit 0 hold (#4827), one withdraw, unstaged" '[ $rc -eq 0 ] && [[ $out == *"hold:"*"already ran"* ]] && [ "$(n_comments)" = $((n+1)) ] && [ ! -e "$PF" ]'
t "17e withdraw (#2223): names the window, used mark, no ask marker" '[[ $body == *"already ran (window w1)"* ]] && [[ $body == *"<!-- queue-ask:used-"* ]] && [[ $body != *"Plan sha256"* ]] && [[ $body != *"<!-- ask"* ]]'
n=$(n_comments); out=$(ROOT_LOG=$T/gl $Q queue-ask 2>&1); rc=$?
t "17f same used plan again: exit 0 hold, no new comment" '[ $rc -eq 0 ] && [ "$(n_comments)" = "$n" ]'
n=$(n_comments); out=$(ROOT_LOG=$T/gl-none $Q queue-ask 2>&1); rc=$?; body=$(last); : "$body"
t "17g plan fresh again: normal ask posted" '[ $rc -eq 0 ] && [ "$(n_comments)" = $((n+1)) ] && [[ $body == *"Plan sha256"* ]]'
# another plan in sudo-plans: post nothing, exit 1
printf '# other\n' > "$T/plans/other.md"
printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"
n=$(n_comments); out=$($Q queue-ask 2>&1); rc=$?
t "18 manual plan staged (#861): exit 0, waiting line, no post, staged plan kept" '[ $rc -eq 0 ] && [ "$out" = "waiting: manual plan other.md staged" ] && [ "$(n_comments)" = "$n" ] && grep -q "^## #11 " "$PF"'
out=$($Q plan 10 2>&1); rc=$?
t "18b plan by hand still refuses (#454 guard)" '[ $rc -eq 1 ] && [[ $out == *"holds other plans"* ]]'
rm "$T/plans/other.md"
# #1902: a staged sudo-plan.md (gsu runs it first) also blocks
printf '# stale\n' > "$T/sudo-plan.md"
n=$(n_comments); out=$($Q queue-ask 2>&1); rc=$?
t "18c sudo-plan.md staged (#1902): queue-ask refuses, names it, no post" '[ $rc -eq 1 ] && [[ $out == *"sudo-plan.md exists"* ]] && [ "$(n_comments)" = "$n" ]'
rm "$T/sudo-plan.md"
# plan cannot be built (bad step): post nothing
printf '# Bad\n/bin/false z\n' > "$R/wiki/queue/10.steps"
g add -A && g commit -qm d && g push -q origin HEAD:main && g fetch -q
printf '%s\n' '#10 [Pending approval] TOTP install' '#11 [Pending approval] Second' '#12 [Pending approval] x' > "$T/list"
n=$(n_comments); out=$($Q queue-ask 2>&1); rc=$?
t "19 plan cannot be built: exit 1, no post" '[ $rc -eq 1 ] && [[ $out == *"not on the allowlist"* ]] && [ "$(n_comments)" = "$n" ]'
# queue withdrawn: stale staged plan removed
printf '' > "$T/list"; out=$($Q queue-ask 2>&1)
t "20 queue empty: staged plan removed" '[ ! -e "$PF" ]'

# --- #652: a card that already passed is moved, never asked for ---
# state: `after` failed once (gh down) but the run is marked seen
export SUDO_LOG_DIR=$T/sudolog; RD=$SUDO_LOG_DIR/20261215-050636
mkdir -p "$RD"; rm -rf "$T/plans" "$T/st"; mkdir "$T/st"
printf '# TOTP\n/bin/true x\n' > "$R/wiki/queue/10.steps"
printf '# Second\n/bin/true y\n' > "$R/wiki/queue/11.steps"
g add -A && g commit -qm e && g push -q origin HEAD:main && g fetch -q
$Q plan 10 > "$RD/plan.md"
{ echo "== step 1 (gsu-check): /bin/true x"; echo "== step 1 exit 0"
  echo "== step 2 (gsu-if-ok): echo QUEUE-RESULT 10 ok"; echo "== step 2 exit 0"; } > "$RD/run.log"
$Q audit 20261215-050636 > "$T/aud" 2>&1
t "21 setup: the fake run reads as 10 ok" 'grep -q "^#10 ok" "$T/aud"'
printf '%s\n' '#10 [Pending approval] TOTP install' '#11 [Pending approval] Second' > "$T/list"
n=$(n_comments); out=$($Q queue-ask 2>&1); body=$(last); : "$body"
t "22 passed card 10 moved to Queued with the note" 'grep -qx "10 Queued" "$T/st/moves" && grep -q "#10 gsu batch: your steps passed. Back to you." "$T/st/notes"'
t "23 ask lists only 11, plan holds only 11" '[ "$(n_comments)" = $((n+1)) ] && [[ $body == *"#11 gsu"* ]] && [[ $body != *"#10 "* ]] && grep -q "^## #11 " "$PF" && ! grep -q "^## #10 " "$PF"'
t "22b #2040: the rescue opens ONE retire PR for 10 only; 11 keeps its steps" '[ "$(wc -l < "$T/st/prs")" = 1 ] && grep -q "pr create --head retire-steps-10-[0-9]* " "$T/st/prs" && RB=$(git -C "$T/origin.git" branch --list "retire-steps-10-*" | tr -d " *" | head -1) && ! git -C "$T/origin.git" show $RB:wiki/queue/10.steps >/dev/null 2>&1 && git -C "$T/origin.git" show $RB:wiki/queue/11.steps >/dev/null'
# every card passed: nothing left, ask withdrawn, no plan-less ask
printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"; rm -f "$T/st/moves"
n=$(n_comments); out=$($Q queue-ask 2>&1); body=$(last); : "$body"
t "24 all passed: moved, ask withdrawn, no plan staged" 'grep -qx "10 Queued" "$T/st/moves" && [ "$(n_comments)" = $((n+1)) ] && [[ $body == *withdrawn* ]] && [[ $body != *"<!-- ask:"* ]] && [ ! -e "$PF" ]'
# steps changed since the pass: planned again, not moved
printf '# TOTP\n/bin/true changed\n' > "$R/wiki/queue/10.steps"
g add -A && g commit -qm f && g push -q origin HEAD:main && g fetch -q
printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"; rm -f "$T/st/moves"
out=$($Q queue-ask 2>&1); body=$(last); : "$body"
t "25 changed steps: not moved, planned and asked" '[ ! -e "$T/st/moves" ] && grep -q "^## #10 " "$PF" && [[ $body == *"#10 gsu"* ]]'
# board move fails: still no plan-less ask, retried next run
printf '# TOTP\n/bin/true x\n' > "$R/wiki/queue/10.steps"
g add -A && g commit -qm g && g push -q origin HEAD:main && g fetch -q
printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"; rm -f "$T/st/notes" "$T/st/prs"
out=$(MOVE_FAILS=1 $Q queue-ask 2>&1)
t "26 move fails: stderr says so, no note, card stays listed" '[[ $out == *"#10 move to Queued failed"* ]] && [ ! -e "$T/st/notes" ] && grep -q "^#10 " "$T/list"'
t "26b #2040: a failed move retires nothing" '[ ! -e "$T/st/prs" ]'

# --- #965: the secretary's "already answered" is not a failure ---
printf '# New\n/bin/true n\n' > "$R/wiki/queue/12.steps"
g add -A && g commit -qm n && g push -q origin HEAD:main && g fetch -q
printf '%s\n' '#12 [Pending approval] New' > "$T/list"
export SECRETARY=$T/secretary
n=$(n_comments); out=$(REFUSE="refused: this question was already asked and answered on o/r#900; use the answer (#420)" $Q queue-ask 2>&1); rc=$?
t "27 answered refusal: exit 0, no comment" '[ $rc -eq 0 ] && [[ $out == *"already asked and answered"* ]] && [ "$(n_comments)" = "$n" ]'
out=$(REFUSE="refused: no ask marker" $Q queue-ask 2>&1); rc=$?
t "28 other refusal still fails" '[ $rc -eq 1 ] && [[ $out == *"secretary say refused"* ]]'
# #2221: a 30-line traceback keeps its LAST line (not the head)
TB=$(for i in $(seq 1 29); do echo "  File \"x$i.py\", line $i, in f"; done; echo "sqlite3.OperationalError: database is locked")
out=$(REFUSE="$TB" $Q queue-ask 2>&1); rc=$?
t "28b traceback: last line kept, exit 1" '[ $rc -eq 1 ] && [[ $out == *"database is locked"* ]]'

# --- #683: run-queue-ask.sh, the timer's wrapper (REPO from board.env)
W=$D/modules/claude/continuous-work/run-queue-ask.sh
export SUDO_LOG_DIR=$T/nolog SECRETARY=$T/secretary APPROVAL_QUEUE_CMD=$Q
export STATE_DIR=$T/wst BOARD_CONFIG=$T/board.env
printf 'PROJECT=1\nREPO=o/r\n' > "$BOARD_CONFIG"
rm -rf "$T/plans" "$T/st"; mkdir "$T/st"
printf '# Steps on main\n/bin/true w\n' > "$R/wiki/queue/40.steps"
g add -A && g commit -qm w && g push -q origin HEAD:main && g fetch -q
printf '%s\n' '#40 [Pending approval] Steps on main' > "$T/list"
WL=$STATE_DIR/queue-ask.log
out=$(env -u REPO sh "$W" 2>&1); rc=$?; body=$(last); : "$body"
t "W1 new gsu card: exit 0, plan staged, ONE ask" '[ $rc -eq 0 ] && grep -q "^## #40 " "$PF" && [ "$(n_comments)" = 1 ] && [[ $body == *"#40 gsu: Steps on main"* ]]'
t "W2 one log line: ok + what queue-ask said" '[ "$(wc -l < "$WL")" = 1 ] && grep -q "queue-ask: ok: posted on #900" "$WL"'
out=$(env -u REPO sh "$W" 2>&1); rc=$?
t "W3 same set again: no new comment, one more log line" '[ $rc -eq 0 ] && [ "$(n_comments)" = 1 ] && [ "$(wc -l < "$WL")" = 2 ] && tail -n 1 "$WL" | grep -q "ok: no change"'
printf '# other\n' > "$T/plans/other.md"
out=$(env -u REPO sh "$W" 2>&1); rc=$?
t "W4 manual plan staged (#861): exit 0, ONE waiting log line, no alert" '[ $rc -eq 0 ] && tail -n 1 "$WL" | grep -q "ok: waiting: manual plan other.md staged" && [ ! -e "$T/st/alerts" ]'
rm "$T/plans/other.md"
# a real failure: a step not on the allowlist (cannot build the plan)
bad() { printf '# Steps on main\n/bin/false %s\n' "$1" > "$R/wiki/queue/40.steps"; g add -A && g commit -qm "b$1" && g push -q origin HEAD:main && g fetch -q; }
bad 1; out=$(env -u REPO sh "$W" 2>&1); rc=$?
t "W4b failure: exit 1, FAILED log line, ONE alert" '[ $rc -eq 1 ] && tail -n 1 "$WL" | grep -q "FAILED (exit 1): approval-queue: .*not on the allowlist" && [ "$(wc -l < "$T/st/alerts")" = 1 ] && grep -q "^alert queue-ask failed: " "$T/st/alerts"'
t "W4c (#1823) log names a kept file with the full output" 'kf=$(tail -n 1 "$WL" | sed -n "s/.*full output: //;s/)\$//p"); [ -s "$kf" ] && grep -q "allowlist" "$kf"'
out=$(env -u REPO sh "$W" 2>&1); rc=$?
t "W5 same failure again: no second alert" '[ $rc -eq 1 ] && [ "$(wc -l < "$T/st/alerts")" = 1 ]'
printf '# Steps on main\n/bin/true w\n' > "$R/wiki/queue/40.steps"; g add -A && g commit -qm fix && g push -q origin HEAD:main && g fetch -q
out=$(env -u REPO sh "$W" 2>&1); rc=$?
t "W6 fixed: exit 0, failing state cleared" '[ $rc -eq 0 ] && [ ! -e "$STATE_DIR/queue-ask-failing" ]'
bad 2; out=$(env -u REPO sh "$W" 2>&1)
t "W7 fails again after a good run: a new alert" '[ "$(wc -l < "$T/st/alerts")" = 2 ]'
printf 'PROJECT=1\n' > "$BOARD_CONFIG"; rm -f "$STATE_DIR/queue-ask-failing"
out=$(env -u REPO sh "$W" 2>&1); rc=$?
t "W8 no REPO in board.env: exit 1, alert says so" '[ $rc -eq 1 ] && tail -n 1 "$T/st/alerts" | grep -q "no REPO= in"'
rm -f "$STATE_DIR/queue-ask-failing"; printf 'garbage\n' > "$BOARD_CONFIG"
out=$(env -u REPO ALERT_FAILS=1 sh "$W" 2>&1); rc=$?
t "W9 alert refused: logged, state not set (retried next run)" '[ $rc -eq 1 ] && tail -n 1 "$WL" | grep -q "alert not queued" && [ ! -e "$STATE_DIR/queue-ask-failing" ]'

# #2216: "# needs switch NAME=VALUE" holds a card until the switch reads it
printf '# Retire\n# needs switch board=new\n/bin/true r\n' > "$R/wiki/queue/50.steps"
g add -A && g commit -qm sw && g push -q origin HEAD:main && g fetch -q
cat > "$T/cutover" <<'C'
#!/bin/sh
[ "$1 $2" = "get board" ] || exit 2
[ -n "${SW_FAILS:-}" ] && exit 1
echo "${SW:-shadow}"
C
chmod +x "$T/cutover"; export CUTOVER_CMD=$T/cutover
printf '%s\n' '#50 [Pending approval] Retire old' > "$T/list"
out=$(SW=shadow $Q queue-ask 2>&1)
t "S1 switch reads shadow: held, no ask, one stderr line" '[[ $out == *"#50 held: switch board reads shadow, needs new"* ]] && ! grep -q "#50 gsu" "$T/st/comments"'
out=$(printf '#50 x\n' | SW=shadow $Q count 2>&1)
t "S2 count leaves the held card out" '[[ $out == *"held"* ]] && [ "$(printf "%s\n" "$out" | tail -n 1)" = 0 ]'
out=$(printf '#50 x\n' | SW=shadow $Q plan 2>&1)
t "S3 plan refuses: no gsu card left" '[[ $out == *"no gsu cards"* ]]'
out=$(SW_FAILS=1 $Q queue-ask 2>&1)
t "S4 cutover fails: held (fail closed)" '[[ $out == *"#50 held: switch board reads ?"* ]] && ! grep -q "#50 gsu" "$T/st/comments"'
out=$(printf '#50 x\n' | SW=new $Q count 2>&1)
t "S5 switch reads new: counted" '[ "$out" = 1 ]'
out=$(SW=new $Q queue-ask 2>&1)
t "S6 switch reads new: offered, one new ask" 'grep -q "#50 gsu: Retire old" "$T/st/comments"'
printf '# Retire\n# needs switch Board=new\n/bin/true r\n' > "$R/wiki/queue/50.steps"
g add -A && g commit -qm bad && g push -q origin HEAD:main && g fetch -q
out=$(printf '#50 x\n' | SW=new $Q count 2>&1)
t "S7 bad line (capital): held even when the switch reads new" '[[ $out == *"#50 held: bad line"* ]]'

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
