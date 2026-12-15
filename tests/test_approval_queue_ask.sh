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
import json, os, sys
a = sys.argv[2:]; S = os.environ["GHSTATE"]
def load(f, d):
    try: return json.load(open(f"{S}/{f}"))
    except OSError: return d
def save(f, v): json.dump(v, open(f"{S}/{f}", "w"))
def field(k): return next(a[i+1][len(k)+1:] for i in range(len(a)) if a[i] == "-f" and a[i+1].startswith(k + "="))
path = a[0]; post = "POST" in a
issues, com = load("issues", []), load("comments", {})
if path.startswith("repos/o/r/issues?"):
    print(json.dumps(issues))
elif path == "repos/o/r/issues" and post:
    i = {"number": 900 + len(issues), "title": field("title")}
    issues.append(i); save("issues", issues); print(json.dumps(i))
elif path.endswith("/comments") and post:
    n = path.split("/")[4]; com.setdefault(n, []).append({"body": field("body")})
    save("comments", com); print("{}")
elif path.endswith("/comments?per_page=100"):
    print(json.dumps(com.get(path.split("/")[4], [])))
else:
    sys.exit("fake gh: " + path)
G
chmod +x "$T/gh"; mkdir "$T/st"
R=$T/repo; mkdir -p "$R/wiki/queue"
printf '# TOTP\n/bin/true x\n' > "$R/wiki/queue/10.steps"
g() { git -C "$R" -c user.name=t -c user.email=t@x "$@"; }
g init -q && g add -A && g commit -qm b && g update-ref refs/remotes/origin/main HEAD
cat > "$T/board" <<B
#!/bin/sh
cat "$T/list"
B
chmod +x "$T/board"
export REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board GH=$T/gh GHSTATE=$T/st REPO=o/r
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
t "3 counts gsu: 1, deploy: 1" '[[ $body == *"gsu: 1 cards, deploy: 1 cards"* ]]'
t "4 lists both cards, run link, ask marker" '[[ $body == *"#10 TOTP install"* ]] && [[ $body == *"#20 Deploy"* ]] && [[ $body == *"Run: https://example.invalid/run/1"* ]] && [[ $body == *"<!-- ask: gsu done|hold -->"* ]]'
t "5 card list lines at most 38 cols" '! sed -n "/^\`\`\`text/,/^\`\`\`$/p" <<<"$body" | awk "length>38" | grep -q .'

out=$($Q queue-ask --run https://example.invalid/run/1 2>&1)
t "6 re-run, no change: no new comment" '[ "$(n_comments)" = 1 ] && [[ $out == *"no change"* ]]'
out=$($Q queue-ask --run https://example.invalid/run/1 2>&1)
t "7 third run: still one comment, one issue" '[ "$(n_comments)" = 1 ] && [ "$(grep -o "\"title\"" "$T/st/issues" | wc -l)" = 1 ]'

printf '%s\n' '#10 [Pending approval] TOTP install' '#20 [Pending approval] Deploy fleet tags' '#21 [Pending approval] Another deploy' > "$T/list"
out=$($Q queue-ask --run https://example.invalid/run/1 2>&1)
t "8 a card added: one NEW ask (2 comments), deploy: 2" '[ "$(n_comments)" = 2 ] && [[ $(last) == *"deploy: 2 cards"* ]]'

printf '' > "$T/list"; out=$($Q queue-ask 2>&1)
t "9 queue empty: ask withdrawn (no ask marker)" '[ "$(n_comments)" = 3 ] && [[ $(last) == *withdrawn* ]] && [[ $(last) != *"<!-- ask:"* ]]'
out=$($Q queue-ask 2>&1)
t "10 still empty: no new comment" '[ "$(n_comments)" = 3 ]'

printf '%s\n' '#10 [Pending approval] TOTP install' > "$T/list"; out=$($Q queue-ask 2>&1)
t "11 queue refills after withdraw: new ask" '[ "$(n_comments)" = 4 ] && [[ $(last) == *"<!-- ask:"* ]]'

# other issue with a similar title is not used (exact title)
python3 -I -c 'import json,sys; f=sys.argv[1]; v=json.load(open(f)); v[0]["title"]="Approval queue 2"; json.dump(v,open(f,"w"))' "$T/st/issues"
out=$($Q queue-ask 2>&1)
t "12 exact title only: a new issue is made" '[ "$(grep -o "\"title\"" "$T/st/issues" | wc -l)" = 2 ]'

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
