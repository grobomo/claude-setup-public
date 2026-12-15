#!/bin/bash
# shellcheck disable=SC2016  # eval strings
# Tests for `approval-queue queue-ask` (#495): ONE ask for the whole
# queue. Fake gh keeps issues and comments in files (stateful), fake
# board prints the Pending-approval list from a file. No network.
set -u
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
assert a[0] == "say" and a[2] == "-F", a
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

printf '' > "$T/list"; out=$($Q queue-ask 2>&1)
t "9 queue empty: ask withdrawn (no ask marker)" '[ "$(n_comments)" = 4 ] && [[ $(last) == *withdrawn* ]] && [[ $(last) != *"<!-- ask:"* ]]'
out=$($Q queue-ask 2>&1)
t "10 still empty: no new comment" '[ "$(n_comments)" = 4 ]'

printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"; out=$($Q queue-ask 2>&1)
t "11 queue refills after withdraw: new ask" '[ "$(n_comments)" = 5 ] && [[ $(last) == *"<!-- ask:"* ]]'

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
# another plan in sudo-plans: post nothing, exit 1
printf '# other\n' > "$T/plans/other.md"
printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"
n=$(n_comments); out=$($Q queue-ask 2>&1); rc=$?
t "18 other plan present: exit 1, no post, staged plan kept" '[ $rc -eq 1 ] && [[ $out == *"holds other plans"* ]] && [ "$(n_comments)" = "$n" ] && grep -q "^## #11 " "$PF"'
rm "$T/plans/other.md"
# plan cannot be built (bad step): post nothing
printf '# Bad\n/bin/false z\n' > "$R/wiki/queue/10.steps"
g add -A && g commit -qm d && g push -q origin HEAD:main && g fetch -q
printf '%s\n' '#10 [Pending approval] TOTP install' '#11 [Pending approval] Second' '#12 [Pending approval] x' > "$T/list"
n=$(n_comments); out=$($Q queue-ask 2>&1); rc=$?
t "19 plan cannot be built: exit 1, no post" '[ $rc -eq 1 ] && [[ $out == *"not on the allowlist"* ]] && [ "$(n_comments)" = "$n" ]'
# queue withdrawn: stale staged plan removed
printf '' > "$T/list"; out=$($Q queue-ask 2>&1)
t "20 queue empty: staged plan removed" '[ ! -e "$PF" ]'

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
