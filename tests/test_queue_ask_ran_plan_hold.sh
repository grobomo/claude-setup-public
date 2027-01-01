#!/bin/bash
# shellcheck disable=SC2034,SC2016  # eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4827: the REAL `approval-queue queue-ask` on a plan that already ran:
# exit 0 + "hold:" line, one withdraw, run-queue-ask.sh logs ok, no
# FAILED, no alert. Every pass after the withdraw restages (newest mark
# is used-HASH, never equal to the ask hash) and must stay exit 0.
# Fixtures (fake gh/secretary/board, bare origin) as in
# test_approval_queue_ask.sh.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=$D/tools/approval-queue
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ck() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; echo "     out: ${out:-}"; fail=1; fi; }
pass=0 fail=0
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
PF=$T/plans/450-approval-queue.md
printf '# Second\n/bin/true y\n' > "$R/wiki/queue/11.steps"
g add -A && g commit -qm c && g push -q origin HEAD:main && g fetch -q
L2="#10 [Pending approval] TOTP install"
L3="#11 [Pending approval] Second"
printf '%s\n%s\n' "$L2" "$L3" > "$T/list"
out=$($Q queue-ask 2>&1); rc=$?
ck "ask for cards 10+11 posted" '[ $rc -eq 0 ] && [ "$(n_comments)" = 1 ] && [ -s "$PF" ]'
# that staged text already ran in gsu window w1
mkdir -p "$T/gl/w1"; printf '\n=== stacked plan: %s ===\n' "${PF##*/}" > "$T/gl/w1/plan.md"; cat "$PF" >> "$T/gl/w1/plan.md"
# cards change (10 only): a different plan, normal ask, new newest mark
printf '%s\n' "$L2" > "$T/list"
out=$(ROOT_LOG=$T/gl $Q queue-ask 2>&1); ck "card 11 gone: new ask" '[ "$(n_comments)" = 2 ]'
# cards back to 10+11: the restaged plan is the used one
printf '%s\n%s\n' "$L2" "$L3" > "$T/list"
for i in 1 2 3 4 5; do
  n=$(n_comments); out=$(ROOT_LOG=$T/gl $Q queue-ask 2>&1); rc=$?
  if [ $i = 1 ]; then want=$((n+1)); else want=$n; fi
  ck "run $i used plan: exit 0, hold line, comments=$want" '[ $rc -eq 0 ] && [[ $out == *"hold: no ask"*"already ran"* ]] && [ "$(n_comments)" = $want ] && [ ! -e "$PF" ]'
done
# the caller: run-queue-ask.sh with the real approval-queue
: > "$T/st/alerts"; rm -f "$T/st/queue-ask.log"
for i in 1 2 3 4 5; do
  ROOT_LOG=$T/gl SECRETARY=$T/secretary STATE_DIR=$T/st \
    sh "$D/modules/claude/continuous-work/run-queue-ask.sh" >/dev/null 2>&1; rc=$?
  ck "run-queue-ask $i: exit 0" '[ $rc -eq 0 ]'
done
out=$(cat "$T/st/queue-ask.log" 2>/dev/null)
ck "log has 5 ok lines, 0 FAILED" '[ "$(grep -c "queue-ask: ok" "$T/st/queue-ask.log")" = 5 ] && ! grep -q FAILED "$T/st/queue-ask.log"'
ck "no alert" '[ ! -s "$T/st/alerts" ]'
exit $fail
