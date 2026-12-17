#!/usr/bin/env bash
# Tests for tools/board with a fake gh (state in a JSON file, no network).
# Usage: bash tests/test_board.sh
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
unset QA_HOURS  # #777: a QA_HOURS from the caller changes the due times
ROOT=$(cd "$(dirname "$0")/.." && pwd)
B="python3 -I $ROOT/tools/board"
T=$(mktemp -d)
# Clean up even when interrupted (Lesson 28).
trap 'rm -rf "$T"' EXIT INT TERM
export BOARD_SNAPSHOT=$T/snap; echo '#7 [Queued] old card' > "$T/snap"
export BOARD_QA=$T/qa.tsv BOARD_PRIOR=$T/prior.json
export NOW_GRACE_MIN=0 BOARD_GONE=$T/gone.json  # #968: old tests move at once; 34g* set a grace
export STATE_DIR=$T/sd0; mkdir -p "$STATE_DIR"  # #553: never the real P0 file
export REFLECT_ENV=$T/none.env  # #786: never the real env file
export LINK_REPO=  # #418: no links unless a test asks
export CLAUDE_AGENT=claude  # #107: not the login name of the test runner
export SECRETARY_DB=$T/none.db BOARD_CONFIG=$T/board.env GH=$T/gh STATE=$T/state.json BOARD_SEEN=$T/seen.json
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

cat > "$T/gh" <<'STUB'
#!/usr/bin/env python3
import json, os, sys
S = os.environ["STATE"]
st = json.load(open(S)) if os.path.exists(S) else {"issues": {}, "items": [], "calls": []}
AO = st.setdefault("agent_opts", [{"name": "claude", "id": "a1", "color": "GRAY", "description": "first"},
                                  {"name": "claude2", "id": "a2", "color": "BLUE", "description": ""}])
a = sys.argv[1:]
st["calls"].append(a)
def opt(name): return {"Inbox": "o1", "Now": "o2", "Next": "o3", "Waiting on user": "o4", "Done": "o5", "Verify": "o6", "Queued": "o7", "Pending approval": "o8"}[name]
names = {"o1": "Inbox", "o2": "Now", "o3": "Next", "o4": "Waiting on user", "o5": "Done", "o6": "Verify", "o7": "Queued", "o8": "Pending approval"}
# #141: after the migration; FAKE_OLD_OPTS=1 = before (no Queued option yet).
OPTS = (["Inbox", "Now", "Next", "Waiting on user", "Verify", "Done"] if os.environ.get("FAKE_OLD_OPTS")
        else ["Now", "Queued", "Waiting on user", "Pending approval", "Verify", "Done"])
def arg(k): return a[a.index(k) + 1]
out = ""
if os.environ.get("FAKE_GH_FAIL"): print("fake gh: down", file=sys.stderr); sys.exit(1)
if a[:2] == ["api", "graphql"]:
    q = a[a.index("-f") + 1]
    proj = {}
    if "updateProjectV2Field" in q:  # #665: options OVERWRITE; no id = new option (FAKE_DROP_IDS=1: ids always new)
        import re
        new = []
        for m in re.finditer(r'\{(?:id:"([^"]*)",)?name:("(?:[^"\\]|\\.)*"),color:([A-Z]+),description:("(?:[^"\\]|\\.)*")\}', q):
            oid = m.group(1) if m.group(1) and not os.environ.get("FAKE_DROP_IDS") else "n%d" % (st.get("nid", 0) + 1)
            if not (m.group(1) and not os.environ.get("FAKE_DROP_IDS")): st["nid"] = st.get("nid", 0) + 1
            new.append({"id": oid, "name": json.loads(m.group(2)), "color": m.group(3), "description": json.loads(m.group(4))})
        alive = {o["id"] for o in new}
        for i in st["items"]:  # a card whose option id is gone loses its value
            if i.get("agent") and not any(o["id"] in alive and o["name"] == i["agent"] for o in new): i.pop("agent")
        st["agent_opts"] = new
        print(json.dumps({"data": {"updateProjectV2Field": {}}})); json.dump(st, open(S, "w")); sys.exit(0)
    if 'field(name:"Status")' in q:
        proj = {"id": "P1", "field": {"id": "F1", "options": [{"name": n, "id": opt(n)}
                for n in OPTS]}}
    # #107: Agent field (FAKE_NO_AGENT=1 = project without it)
    if 'field(name:"Agent")' in q:
        proj = {"id": "P1", "field": None if os.environ.get("FAKE_NO_AGENT") else
                {"id": "FA", "options": AO}}
    if "items(" in q:
        proj["items"] = {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": [
            {"id": i["id"], "updatedAt": i.get("updated", "2026-01-01T00:00:00Z"), "content": {"number": int(i["n"]), "title": st["issues"][i["n"]]["title"], "state": st["issues"][i["n"]].get("state", "OPEN"),
              # #423: rank queries (labels(...)) also get labels + Agent
              **({"labels": {"nodes": [{"name": l} for l in st["issues"][i["n"]].get("labels", [])]}} if "labels(" in q else {})},
             **({"agent": {"name": i["agent"]} if i.get("agent") else None} if "labels(" in q else {}),
             "fieldValueByName": {"name": i["status"]} if i.get("status") else None} for i in st["items"]]}
    root = "viewer" if "viewer{" in q else "repositoryOwner"
    out = json.dumps({"data": {root: {"projectV2": proj}}})
elif a[:2] == ["project", "item-add"]:
    n = arg("--url").rsplit("/", 1)[1]; iid = "I" + n
    st["items"].append({"id": iid, "n": n}); out = json.dumps({"id": iid})
elif a[:2] == ["project", "item-edit"]:
    for i in st["items"]:
        if i["id"] != arg("--id"): continue
        if arg("--field-id") == "FA" and "--clear" in a: i.pop("agent", None)
        elif arg("--field-id") == "FA": i["agent"] = next(o["name"] for o in AO if o["id"] == arg("--single-select-option-id"))
        else: i["status"] = None if "--clear" in a else names[arg("--single-select-option-id")]
elif a[:2] == ["label", "create"] and a[2] != "by-claude":  # #456
    if a[2] in st.setdefault("labels", []): print("label already exists", file=sys.stderr); json.dump(st, open(S, "w")); sys.exit(1)
    if os.environ.get("FAKE_LABEL_FAIL"): print("boom", file=sys.stderr); sys.exit(1)
    st["labels"].append(a[2])
elif a[:2] == ["issue", "create"]:
    miss = [x for k, x in enumerate(a) if k and a[k-1] == "--label" and x.startswith("p0-of-") and x[6:].isdigit() and x not in st.get("labels", [])]
    if miss: print("could not add label: '%s' not found" % miss[0], file=sys.stderr); sys.exit(1)
    n = str(len(st["issues"]) + 1); st["issues"][n] = {"title": arg("--title"), "state": "OPEN", "body": arg("--body"),
        "labels": [a[k + 1] for k, x in enumerate(a) if x == "--label"]}  # #423
    out = "https://github.com/OWNER/REPO/issues/" + n
elif a[:2] == ["issue", "edit"] and "--add-label" in a:  # #410
    st["issues"].setdefault(a[2], {"state": "OPEN"}).setdefault("labels", []).append(arg("--add-label"))
elif a[:2] == ["issue", "edit"] and "--remove-label" in a:  # #655
    l = st["issues"].setdefault(a[2], {"state": "OPEN"}).setdefault("labels", [])
    if arg("--remove-label") in l: l.remove(arg("--remove-label"))
elif a[:2] == ["issue", "view"] and "labels" in a:  # #655: --jq .labels[].name
    out = "\n".join(st["issues"].get(a[2], {}).get("labels", []))
elif a[:2] == ["issue", "edit"]: st["issues"].setdefault(a[2], {"state": "OPEN"})["title"] = arg("--title")
elif a[:2] == ["issue", "close"]:
    n = a[4].rsplit("/", 1)[-1]; st["issues"][n]["state"] = "CLOSED"
    if "-c" in a: st.setdefault("closenotes", {})[n] = arg("-c")
elif a[:2] == ["issue", "reopen"]: st["issues"][a[4]]["state"] = "OPEN"
elif a[0] == "api" and a[1] == "--paginate":  # one issue's comments, --jq '.[] | .body | @json'
    out = "\n".join(json.dumps(x) for x in st.get("icomments", {}).get(a[2].split("/")[-2], []))
elif a[0] == "api" and "/issues/comments" in a[1]: out = json.dumps(st.get("comments", []))
elif a[0] == "api" and a[1].rsplit("/", 1)[-1].isdigit():  # one issue, --jq .body
    out = st["issues"].get(a[1].rsplit("/", 1)[-1], {}).get("body", "")
json.dump(st, open(S, "w"))
print(out)
STUB
chmod +x "$T/gh"
labels() { python3 -c 'import json,sys; print(" ".join(json.load(open(sys.argv[1]))["issues"][sys.argv[2]].get("labels", [])))' "$STATE" "$1"; }
title() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][sys.argv[2]]["title"])' "$STATE" "$1"; }
state() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][sys.argv[2]]["state"])' "$STATE" "$1"; }

out=$($B now "x" 2>&1); rc=$?
check "1 no config: clear error" '[ $rc -eq 1 ] && [[ "$out" == *"no config"* ]]'
printf 'REPO=OWNER/REPO\nDOING=1\n' > "$BOARD_CONFIG"

out=$($B add Now "Doing now: setup" 2>&1); rc=$?
check "2 add: issue + card in Now" '[ $rc -eq 0 ] && [[ "$out" == "Now: #1 Doing now: setup" ]]'
check "2s add: snapshot gets the card, keeps others" 'grep -qx "#1 \[Now\] Doing now: setup" "$T/snap" && grep -q "^#7 " "$T/snap"'
out=$($B now "building   the board
hooks" 2>&1); rc=$?
check "3 now: title set, whitespace squeezed" '[ $rc -eq 0 ] && [ "$(title 1)" = "Doing now: building the board hooks" ]'
out=$($B now "$(printf 'x%.0s' $(seq 300))" 2>&1)
check "4 now: title cut to 120 chars" '[ ${#out} -eq 120 ]'
out=$($B add "waiting on user" "Answer Q1" "body" 2>&1); rc=$?
check "5 add: status name case-insensitive" '[ $rc -eq 0 ] && [[ "$out" == "Waiting on user: #2 Answer Q1" ]]'
out=$($B add Done "Finished thing" 2>&1)
check "6 add Done: issue closed" '[ "$(state 3)" = CLOSED ]'
out=$($B move 2 "done" 2>&1); rc=$?
check "7g #167 move open issue to Done: refused, still open" '[ $rc -ne 0 ] && [ "$(state 2)" = OPEN ] && [[ "$out" == *"#2 is open: use '\''board verify 2'\'' (auto-closes after 48 h)"* ]]'
out=$($B move 2 "done" --user-asked 2>&1); rc=$?
check "7 move to Done: closed" '[ $rc -eq 0 ] && [ "$(state 2)" = CLOSED ] && [[ "$out" == "#2 -> Done" ]]'
check "7s move to Done: card leaves the snapshot" '! grep -q "^#2 " "$T/snap"'
out=$($B move "#2" Next 2>&1)
check "8 move back (#N form, old name Next): reopened, in Queued" '[ "$(state 2)" = OPEN ] && [ "$out" = "#2 -> Queued" ]'
check "8s move to Queued: snapshot line with title" 'grep -qx "#2 \[Queued\] Answer Q1" "$T/snap"'
$B now "building the board hooks" >/dev/null
out=$($B list Now Queued 2>&1); rc=$?
check "9 list: only the asked columns, in order" '[ $rc -eq 0 ] && [ "$out" = "#1 [Now] Doing now: building the board hooks"$'"'"'\n'"'"'"#2 [Queued] Answer Q1" ]'
out=$($B add Later "x" 2>&1); rc=$?
check "10 unknown status: usage error, nothing made" '[ $rc -eq 2 ] && [[ "$out" == *"unknown status"* ]] && [ "$(python3 -c "import json;print(len(json.load(open(\"$STATE\"))[\"issues\"]))")" = 3 ]'
out=$($B move 99 Done 2>&1); rc=$?
check "11 move unknown card: error" '[ $rc -eq 1 ] && [[ "$out" == *"not on the board"* ]]'
out=$($B add backlog "Someday thing" 2>&1); rc=$?
raw() { python3 -c 'import json,sys; print([i.get("status") for i in json.load(open(sys.argv[1]))["items"] if i["n"]==sys.argv[2]][0])' "$STATE" "$1"; }
check "18 add backlog (old name): card in Queued, issue open (#141)" '[ $rc -eq 0 ] && [ "$out" = "Queued: #4 Someday thing" ] && [ "$(state 4)" = OPEN ] && [ "$(raw 4)" = Queued ]'
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); [i.update(status=v) for i in s["items"] for k,v in (("2","Inbox"),("4",None)) if i["n"]==k]; json.dump(s,open(sys.argv[1],"w"))' "$STATE"
out=$($B list Queued 2>&1); rc=$?
check "19 old Inbox and no-status cards read as Queued (#141)" '[ $rc -eq 0 ] && [ "$out" = "#2 [Queued] Answer Q1"$'"'"'\n'"'"'"#4 [Queued] Someday thing" ]'
check "20 list Inbox/Next/Backlog = list Queued (aliases)" '[ "$($B list Inbox)" = "$out" ] && [ "$($B list next)" = "$out" ] && [ "$($B list Backlog)" = "$out" ]'
out=$(FAKE_OLD_OPTS=1 $B move 2 Queued 2>&1); rc=$?
check "20b before the Queued option exists: move clears status (migration)" '[ $rc -eq 0 ] && [ "$out" = "#2 -> Queued" ] && [ "$(raw 2)" = None ]'
$B move 2 Queued >/dev/null
check "20c with the option: move sets Queued" '[ "$(raw 2)" = Queued ]'
out=$($B list 2>&1)
check "20d list all: one Queued group, no Inbox/Next/Backlog" '[[ "$out" == *"[Queued]"* ]] && [[ "$out" != *"[Inbox]"* && "$out" != *"[Next]"* && "$out" != *"[Backlog]"* && "$out" != *"[None]"* ]]'
out=$(FAKE_GH_FAIL=1 $B now "y" 2>&1); rc=$?
check "12 gh fails: exit 1 with message" '[ $rc -eq 1 ] && [[ "$out" == *"failed"* ]]'
out=$($B 2>&1); rc=$?
check "13 no args: help, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *"board now"* ]]'

comment() { python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); c=s.setdefault("comments",[]); c.append({"id":len(c)+1,"body":sys.argv[3],"user":{"type":sys.argv[4]},"issue_url":"https://api.github.com/repos/O/R/issues/"+sys.argv[2]}); json.dump(s,open(sys.argv[1],"w"))' "$STATE" "$1" "$2" "${3:-User}"; }
out=$($B news 2>&1); rc=$?
check "14 news, first call: baseline, nothing old reported" '[ $rc -eq 0 ] && [ -z "$out" ] && [ -s $T/seen.json ]'
comment 2 "Yes after hardening works"; comment 2 "[claude] done, see CI"
comment 2 "[L2] Brief: x"; comment 2 "[router] Queued for claude2"
comment 2 "[L3 claude3] PR opened"
comment 2 "[L4 claude] manager says hi"
out=$($B news 2>&1)
check "15 news: user comment shown, [claude]/[L4 claude]/[L2]/[router]/[L3 claude3] skipped (#276, #299)" '[ "$out" = "#2 comment: Yes after hardening works" ]'
out=$($B news 2>&1)
check "16 news again: nothing (marked seen)" '[ -z "$out" ]'
comment 2 "Heartbeat is back (1 min old). Closing." Bot
out=$($B news 2>&1)
check "16b news: bot comment (workflow) not shown as user" '[ -z "$out" ]'
$B add Queued "Please look at X" >/dev/null
out=$($B news 2>&1)
check "17 news: card new on the board shown once (#141)" '[ "$out" = "#5 new card: Please look at X" ] && [ -z "$($B news 2>&1)" ]'
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s.pop("cards",None); s["inbox"]=[]; json.dump(s,open(sys.argv[1],"w"))' "$BOARD_SEEN"
out=$($B news 2>&1)
check "17b news after upgrade (old seen file): no flood of old cards" '[ -z "$out" ] && ! grep -q inbox "$BOARD_SEEN"'

# #8 (2026-12-08): Waiting on user only with an open question
icomment() { python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s.setdefault("icomments",{}).setdefault(sys.argv[2],[]).append(sys.argv[3]); json.dump(s,open(sys.argv[1],"w"))' "$STATE" "$1" "$2"; }
icomment 2 "[claude] Status: built, nothing to ask."
out=$($B move 2 "Waiting on user" 2>&1); rc=$?
check "40 waiting without a question: refused, card stays" '[ $rc -eq 1 ] && [[ "$out" == *"no open question"* ]] && ! $B list "Waiting on user" | grep -q "^#2 "'
python3 - "$T/q.db" <<'PYDB'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("CREATE TABLE outbox(id INTEGER PRIMARY KEY, item, issue, body, created, tries, last_error, sent_at, repo)")
c.execute("INSERT INTO outbox(issue, body, repo) VALUES(2, 'Which one? <!-- ask: a|b -->', 'OWNER/REPO')"); c.commit()
PYDB
out=$(SECRETARY_DB=$T/q.db $B move 2 "Waiting on user" 2>&1); rc=$?
check "41 question still in the secretary outbox: accepted" '[ $rc -eq 0 ] && [[ "$out" == "#2 -> Waiting on user" ]]'
$B move 2 Queued >/dev/null
icomment 2 "[claude] Which one? <!-- ask: a|b -->"
out=$($B move 2 "Waiting on user" 2>&1); rc=$?
check "42 posted question: accepted" '[ $rc -eq 0 ]'
$B move 2 Queued >/dev/null
icomment 2 "[claude] replied: short note after the question"
out=$($B move 2 "Waiting on user" 2>&1); rc=$?
check "44 my note after the question: still open, accepted" '[ $rc -eq 0 ]'
icomment 2 "Answer: go with A"
out=$($B lint 2>&1)
check "43 lint: waiting card whose question was answered is flagged" '[[ "$out" == *"#2 in [Waiting on user] but asks nothing open"* ]]'
comment 2 "Answer: go with A"
out=$($B news 2>&1)
check "23 user comment on a waiting card: -> Queued, not Now (#219)" '[ "$out" = "#2 comment: Answer: go with A (card moved to Queued)" ] && $B list Queued | grep -q "^#2 \[Queued\]" && grep -q "^#2 \[Queued\]" "$T/snap"'
icomment 2 "Late note"
icomment 2 "[claude] Got it. More? <!-- ask: a|b -->"
$B move 2 "Waiting on user" >/dev/null
comment 2 "Late note"
out=$($B news 2>&1)
check "45 news: comment I already answered: card stays" '[ "$out" = "#2 comment: Late note (already answered, card stays)" ] && $B list "Waiting on user" | grep -q "^#2 "'
$B add Queued "Fix the firewall rules" >/dev/null; $B add Queued "Fix firewall rules!" >/dev/null; $B add Now "Write backup restore drill" >/dev/null
out=$(LINT_DAYS=100000 $B lint 2>&1); rc=$?
check "24 lint: near-equal titles flagged, others not" '[ $rc -eq 0 ] && [ "$(echo "$out" | grep -c "may be duplicates")" = 1 ] && [[ "$out" == *"Fix the firewall rules"*"Fix firewall rules!"* ]] && [[ "$out" != *"untouched"* ]]'
out=$(LINT_DAYS=1 $B lint 2>&1)
check "25 lint: stale open cards in Now/Waiting, not Done" '[[ "$out" == *"[Now] untouched"*"Write backup restore drill"* ]] && [[ "$out" != *"[Done]"* ]]'
check "25d lint: Queued cards are never stale (wait by design, #141)" '[[ "$out" != *"[Queued] untouched"* ]]'
# Issue state vs column: closed in the GitHub app but left in Now; a Done card reopened.
setst() { python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); n=[k for k,v in s["issues"].items() if v["title"]==sys.argv[2]][0]; s["issues"][n]["state"]=sys.argv[3]; json.dump(s,open(sys.argv[1],"w"))' "$STATE" "$1" "$2"; }
setst "Write backup restore drill" CLOSED; done_t=$(python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); print([s["issues"][i["n"]]["title"] for i in s["items"] if i.get("status")=="Done"][0])' "$STATE"); setst "$done_t" OPEN
out=$(LINT_DAYS=100000 $B lint 2>&1)
check "25b lint: closed issue not in Done flagged" '[[ "$out" == *"closed but in [Now]"*"Write backup restore drill"* ]]'
check "25c lint: open issue in Done flagged" '[[ "$out" == *"open but in [Done]"*"$done_t"* ]] && [ "$(echo "$out" | grep -c " but in ")" = 2 ]'
setst "Write backup restore drill" OPEN; setst "$done_t" CLOSED
calls() { python3 -c 'import json,sys; print("\n".join(" ".join(c) for c in json.load(open(sys.argv[1]))["calls"]))' "$STATE"; }
check "21 never the costly item-list/field-list (GraphQL budget)" '! calls | grep -qE "^project (item-list|field-list)"'
printf 'REPO=OWNER/REPO\nDOING=1\nPROJECT_OWNER=someorg\n' > "$T/org.env"
me=$($B list 2>&1); out=$(BOARD_CONFIG=$T/org.env $B list 2>&1); rc=$?
check "22 named user (user or org): repositoryOwner query, same cards" '[ $rc -eq 0 ] && [ -n "$out" ] && [ "$out" = "$me" ] && calls | tail -1 | grep -q "repositoryOwner(login:\$o)" && calls | tail -1 | grep -q "o=someorg"'
# adopt: an issue made outside the board (seen: #53, #56, #57)
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s["issues"]["90"]={"title":"made in the GitHub app","state":"OPEN"}; json.dump(s,open(sys.argv[1],"w"))' "$STATE"
out=$($B adopt 90 2>&1); rc=$?
check "26 adopt: off-board issue -> Queued, manager label (#990)" '[ $rc -eq 0 ] && [ "$out" = "#90 -> Queued (adopted, manager)" ] && $B list Queued | grep -q "^#90 \[Queued\]" && [ "$(labels 90)" = manager ]'
out=$($B adopt "#90" 2>&1)
check "27 adopt again: no second card" '[ "$out" = "#90 already on the board" ] && [ "$(python3 -c "import json,sys; print(sum(1 for i in json.load(open(sys.argv[1]))[\"items\"] if i[\"n\"]==\"90\"))" "$STATE")" = 1 ]'
# #990: adopt follows the #901 opt-out rule (manager_labels)
mkiss() { python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s["issues"][sys.argv[2]]={"title":"t"+sys.argv[2],"state":"OPEN","labels":sys.argv[3:]}; json.dump(s,open(sys.argv[1],"w"))' "$STATE" "$@"; }
mkiss 9901 worker-ok; out=$($B adopt 9901 2>&1)
check "27b adopt worker-ok issue: no manager label (#990)" '[ "$out" = "#9901 -> Queued (adopted)" ] && [ "$(labels 9901)" = worker-ok ]'
mkiss 9902 manager; out=$($B adopt 9902 2>&1)
check "27c adopt manager issue: label not added twice (#990)" '[ "$out" = "#9902 -> Queued (adopted)" ] && [ "$(labels 9902)" = manager ]'
mkiss 9903; out=$(CLAUDE_AGENT=claude3 $B adopt 9903 2>&1)
check "27d adopt as claude3: no label (#990)" '[ "$out" = "#9903 -> Queued (adopted)" ] && [ -z "$(labels 9903)" ]'
nc=$(calls | wc -l); out=$($B adopt 9903 2>&1)
check "27e adopt again as manager: unchanged, no label (#990)" '[ "$out" = "#9903 already on the board" ] && [ -z "$(labels 9903)" ] && ! calls | tail -n +$((nc+1)) | grep -q "^issue edit"'
check "28 add labels Claude's issues by-claude" 'python3 -c "import json,sys; c=json.load(open(sys.argv[1]))[\"calls\"]; sys.exit(0 if any(x[:2]==[\"issue\",\"create\"] and \"by-claude\" in x for x in c) else 1)" "$STATE"'
# answered: the user commented on a waiting card
icomment 90 "[claude] Which? <!-- ask: a|b -->"
$B move 90 "waiting on user" >/dev/null
check "28b #90 really waiting before answered" '$B list "Waiting on user" | grep -q "^#90 "'
out=$($B answered 90 2>&1)
check "29 answered: Waiting on user -> Queued (#87, #141)" '[ "$out" = "#90 -> Queued (user answered)" ] && $B list Queued | grep -q "^#90 "'
check "29b answered on a Queued card: unchanged" '[ "$($B answered 90 2>&1)" = "#90 unchanged" ]'
out=$($B answered 90 2>&1)
$B focus 90 >/dev/null; out=$($B answered 90 2>&1)
check "30 answered on a card already in Now: unchanged" '[ "$out" = "#90 unchanged" ]'
$B move 90 Parked >/dev/null 2>&1 || $B verify 90 --no-test t >/dev/null; out=$($B answered 90 2>&1)
check "31 answered on a Verify card: -> Queued (#87)" '[ "$out" = "#90 -> Queued (user answered)" ]'
$B move 90 Done --user-asked >/dev/null; out=$($B answered 90 2>&1)
check "32 answered on a Done card: unchanged (review handles it)" '[ "$out" = "#90 unchanged" ]'
# focus (#87): Now holds only the card being worked on (#91 adopted as a worker: no manager label, K1-K4 need none, #990)
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s["issues"]["91"]={"title":"other","state":"OPEN"}; json.dump(s,open(sys.argv[1],"w"))' "$STATE"
CLAUDE_AGENT=claude3 $B adopt 91 >/dev/null; $B focus 91 >/dev/null; $B move 90 Queued >/dev/null
out=$($B focus 90 2>&1); rc=$?
check "33 focus: #90 -> Now, other Now card #91 -> Queued (#87)" '[ $rc -eq 0 ] && [[ "$out" == *"#90 -> Now (focus)"* && "$out" == *"#91 -> Queued (not active)"* ]] && [ "$($B list Now)" = "$($B list Now | grep "^#90 ")" ] && $B list Queued | grep -q "^#91 "'
out=$($B focus 90 2>&1)
check "34 focus again: nothing to move" '[ "$out" = "#90 already Now" ]'
# #132: a card focused from Verify goes back to Verify, not Queued
$B move 91 Verify >/dev/null; $B focus 91 >/dev/null
out=$($B focus 90 2>&1)
check "34b focus away: Verify card goes back to Verify (#132)" '[[ "$out" == *"#91 -> Verify (not active)"* ]] && $B list Verify | grep -q "^#91 " && [ "$(cat "$BOARD_PRIOR")" = "{}" ]'
out=$($B focus 91 2>&1)
check "34c from Queued: back to Queued (no memory)" '[[ "$out" == *"#90 -> Queued (not active)"* ]]'
$B move 91 Verify >/dev/null; $B focus 91 >/dev/null; $B move 91 Queued >/dev/null
check "34d explicit move clears the memory" '[ "$(cat "$BOARD_PRIOR")" = "{}" ]'
# #607: Pending approval / Waiting on user also go back
icomment 91 "[claude] Which? <!-- ask: a|b -->"
for col in "Pending approval" "Waiting on user" Verify Queued; do
  $B move 91 "$col" >/dev/null; $B focus 91 >/dev/null
  $B focus 90 >/dev/null
  check "34x $col -> Now -> away: back in $col (#607)" '$B list "$col" | grep -q "^#91 "'
done
$B move 90 Queued >/dev/null  # back to the state 34e expects
echo garbage > "$BOARD_PRIOR"; out=$($B focus 90 2>&1); rc=$?
check "34e unreadable memory file: focus still works" '[ $rc -eq 0 ] && [[ "$out" == *"#90 -> Now (focus)"* ]]'
echo '{"91": "Verify"}' > "$BOARD_PRIOR"; $B focus 91 >/dev/null; out=$($B focus 90 2>&1)
check "34f stale memory (card left Verify another way): Queued" '[[ "$out" == *"#91 -> Queued (not active)"* ]]'
agent() { python3 -c 'import json,sys; print(next((i.get("agent") or "-") for i in json.load(open(sys.argv[1]))["items"] if i["n"]==sys.argv[2]))' "$STATE" "$1"; }
# #219: move N Now is refused; task lines decide Now (sync-now)
$B focus 90 >/dev/null; out=$($B move 91 Now 2>&1); rc=$?
check "34g move Now: refused with a hint (#219)" '[ $rc -ne 0 ] && [[ "$out" == *"tools/doing"* ]] && [ "$($B list Now)" = "$($B list Now | grep "^#90 ")" ]'
printf '91 claude2\n92 claude\n' > "$T/now.txt"
export BOARD_NOW="cat $T/now.txt"
out=$($B sync-now 2>&1); rc=$?
check "34h sync-now: listed card -> Now with its agent, other Now -> Queued, unknown #92 ignored (#219)" '[ $rc -eq 0 ] && [[ "$out" == *"#91 -> Now (focus)"* && "$out" == *"#90 -> Queued (not active)"* && "$out" == *"Now: #91 #92"* ]] && [ "$(agent 91)" = claude2 ] && [ "$($B list Now | grep -c "^#")" = 1 ]'
out=$($B sync-now 2>&1)
check "34i sync-now again: nothing moves (idempotent)" '[ "$out" = "Now: #91 #92" ]'
# #819: one project read per sync-now (was 2-3 plus focus's own)
reads() { python3 -c 'import json,sys; print(sum(1 for c in json.load(open(sys.argv[1]))["calls"] if c[:2]==["api","graphql"] and "items(first" in " ".join(c)))' "$STATE"; }
r0=$(reads); out=$($B sync-now 2>&1); r1=$(reads)
check "34z sync-now reads the project items once (#819)" '[ $((r1-r0)) = 1 ] && [ "$out" = "Now: #91 #92" ]'
# #310: prior memory lost, QA watch row survives: back to Verify
printf '90 claude\n' > "$T/now.txt"; $B sync-now >/dev/null; $B verify 90 --no-test t >/dev/null
$B focus 90 >/dev/null; echo '{}' > "$BOARD_PRIOR"
printf '91 claude2\n' > "$T/now.txt"; out=$($B sync-now 2>&1)
check "34j sync-now: lost memory + QA row -> back to Verify (#310)" '[[ "$out" == *"#90 -> Verify (not active)"* ]]'
: > "$T/now.txt"; out=$($B sync-now 2>&1)
check "34j sync-now, no task lines: Now emptied" '[[ "$out" == *"#91 -> Queued (not active)"* && "$out" == *"Now: (empty)"* ]] && [ -z "$($B list Now | grep "^#")" ]'
# #752: back to Queued clears the Agent; Verify keeps it
printf '91 claude2\n' > "$T/now.txt"; $B sync-now >/dev/null
check "34r setup: #91 Now with Agent claude2" '[ "$(agent 91)" = claude2 ]'
: > "$T/now.txt"; $B sync-now >/dev/null
check "34r sync-now: card back to Queued loses its Agent (#752)" '$B list Queued | grep -q "^#91 " && [ "$(agent 91)" = - ]'
printf '90 claude\n' > "$T/now.txt"; $B sync-now >/dev/null; $B verify 90 --no-test t >/dev/null
$B focus 90 >/dev/null; : > "$T/now.txt"; $B sync-now >/dev/null
check "34s sync-now: card back to Verify keeps its Agent (#752)" '$B list Verify | grep -q "^#90 " && [ "$(agent 90)" != - ]'
# #968: grace period: a Now card leaves only after its line has been
# gone NOW_GRACE_MIN minutes; a line back in time moves nothing
edits() { python3 -c 'import json,sys; print(sum(1 for c in json.load(open(sys.argv[1]))["calls"] if c[:2]==["project","item-edit"] and "F1" in c))' "$STATE"; }
printf '91 claude2\n' > "$T/now.txt"; $B sync-now >/dev/null
e0=$(edits); : > "$T/now.txt"
out=$(NOW_GRACE_MIN=30 BOARD_TIME=1000000 $B sync-now 2>&1)
check "34ga grace: line gone, card stays in Now, no move (#968)" '[ "$out" = "Now: (empty)" ] && $B list Now | grep -q "^#91 " && [ "$(edits)" = "$e0" ] && grep -q "\"91\": 1000000" "$BOARD_GONE"'
out=$(NOW_GRACE_MIN=30 BOARD_TIME=1001000 $B focus 90 2>&1)
check "34gb grace: focus elsewhere inside grace keeps #91 Now (#968)" '[[ "$out" != *"#91 ->"* ]] && $B list Now | grep -q "^#91 "'
out=$(NOW_GRACE_MIN=30 BOARD_TIME=1001100 $B move 90 Verify 2>&1)
check "34gb2 grace: an explicit move out of Now stays immediate (#968)" '$B list Verify | grep -q "^#90 "'
printf '91 claude2\n' > "$T/now.txt"
out=$(NOW_GRACE_MIN=30 BOARD_TIME=1001200 $B sync-now 2>&1)
check "34gc grace: line back after 20 min, #91 never left Now, gone memory cleared (#968)" '[[ "$out" != *"#91 ->"* ]] && $B list Now | grep -q "^#91 " && [ "$(cat "$BOARD_GONE")" = "{}" ]'
: > "$T/now.txt"; NOW_GRACE_MIN=30 BOARD_TIME=2000000 $B sync-now >/dev/null
e0=$(edits); out=$(NOW_GRACE_MIN=30 BOARD_TIME=2001860 $B sync-now 2>&1)
check "34gd grace: line gone 31 min, exactly one move -> Queued (#968)" '[[ "$out" == *"#91 -> Queued (not active)"* ]] && [ $(( $(edits) - e0 )) = 1 ] && [ -z "$($B list Now | grep "^#")" ]'
NOW_GRACE_MIN=30 BOARD_TIME=2001900 $B sync-now >/dev/null
check "34ge grace: next run forgets the moved card (#968)" '[ "$(cat "$BOARD_GONE")" = "{}" ]'
# #380: a stale task line must not pull a card out of Verify
printf '90 claude\n' > "$T/now.txt"; $B sync-now >/dev/null; $B verify 90 >/dev/null
out=$($B sync-now 2>&1)
check "34m sync-now: card in Verify stays in Verify (#380)" '[[ "$out" != *"#90 -> Now"* ]] && [[ "$($B list Verify)" == *"#90 "* ]] && [ -z "$($B list Now | grep "^#")" ]'
$B move 90 Queued >/dev/null; : > "$T/now.txt"; $B sync-now >/dev/null
# #657: a task line must not pull a card out of Pending approval / Waiting on user
for col in "Pending approval" "Waiting on user"; do
  $B move 90 "$col" >/dev/null; printf '90 claude\n' > "$T/now.txt"
  out=$($B sync-now 2>&1)
  check "34n sync-now: card in $col stays there (#657)" '[[ "$out" != *"#90 -> Now"* ]] && $B list "$col" | grep -q "^#90 " && [ -z "$($B list Now | grep "^#")" ]'
done
$B move 90 Queued >/dev/null; : > "$T/now.txt"; $B sync-now >/dev/null
out=$(BOARD_NOW=false $B sync-now 2>&1); rc=$?
check "34k sync-now, rule fails: error, board unchanged" '[ $rc -ne 0 ] && [[ "$out" == *"board unchanged"* ]]'
# #553: the active P0 card stays Now with no task line
printf '91 claude2\n' > "$T/now.txt"; $B sync-now >/dev/null
echo '{"card": 90}' > "$STATE_DIR/P0"
out=$($B sync-now 2>&1)
check "34n P0 set, no line for it: card in Now with the line's card (#553)" '[[ "$out" == *"#90 -> Now (focus)"* && "$out" == *"Now: #91 #90"* ]]'
out=$($B sync-now 2>&1)
check "34o P0 sync again: idempotent (#553)" '[ "$out" = "Now: #91 #90" ]'
$B verify 90 --no-test t >/dev/null; out=$($B sync-now 2>&1)
check "34p P0 card in Verify stays in Verify (#553)" '[[ "$out" == "Now: #91" ]] && [[ "$($B list Verify)" == *"#90 "* ]]'
$B move 90 Queued >/dev/null
echo '{"card": "x"}' > "$STATE_DIR/P0"; out=$($B sync-now 2>&1)
check "34q P0 bad card: warning, today's behaviour (#553)" '[[ "$out" == *"WARNING"* && "$out" == *"Now: #91"* && "$out" != *"#90"* ]]'
echo 'not json' > "$STATE_DIR/P0"; out=$($B sync-now 2>&1)
check "34r P0 not JSON: warning, today's behaviour (#553)" '[[ "$out" == *"WARNING"* && "$out" == *"Now: #91"* ]]'
# #573: a P0 card in Waiting on user is left alone
echo '{"card": 90}' > "$STATE_DIR/P0"
icomment 90 "[claude] Which? <!-- ask: a|b -->"
$B move 90 "waiting on user" >/dev/null; out=$($B sync-now 2>&1)
check "34t P0 card in Waiting on user stays there (#573)" '[ "$out" = "Now: #91" ] && $B list "Waiting on user" | grep -q "^#90 "'
$B move 90 Queued >/dev/null; out=$($B sync-now 2>&1)
check "34u P0 card in Queued still goes to Now (#573)" '[[ "$out" == *"#90 -> Now (focus)"* ]]'
# #589: the active P0 card is tagged {p0-active} (list + snapshot)
out=$($B list Now 2>&1)
check "34v list: P0 card tagged, others not (#589)" '[[ "$out" == *"#90 [Now] "*"{p0-active}"* ]] && ! printf "%s\n" "$out" | grep -v "^#90 " | grep -q p0-active'
check "34w snapshot line of the P0 card tagged once (#589)" '[ "$(grep "^#90 " "$T/snap" | grep -o "{p0-active}" | wc -l)" = 1 ] && ! grep -v "^#90 " "$T/snap" | grep -q p0-active'
echo 'not json' > "$STATE_DIR/P0"; out=$($B list Now 2>&1)
check "34x bad P0 file: list has no WARNING, no tag (#589)" '[[ "$out" != *WARNING* && "$out" != *p0-active* ]]'
echo '{"card": 90}' > "$STATE_DIR/P0"
$B move 90 Queued >/dev/null
rm "$STATE_DIR/P0"; out=$($B sync-now 2>&1)
check "34s no P0 file: today's behaviour, no warning (#553)" '[ "$out" = "Now: #91" ]'
$B move 90 Queued >/dev/null
check "34y P0 cleared: next move drops the stale tag (#589)" 'grep -q "^#90 " "$T/snap" && ! grep -q p0-active "$T/snap" && ! $B list Queued | grep -q p0-active'
unset BOARD_NOW
# #219: real rule; extra status dir from board.env, not the env
mkdir -p "$T/sd1" "$T/sd2"; cp "$T/board.env" "$T/board.env.bak"
echo "CLAUDE_STATUS_DIRS=$T/sd2" >> "$T/board.env"
printf '{"name":"claude2","time":%s,"text":"x"}' "$(date +%s)" > "$T/sd2/c2.json"
printf '{"time":1,"task":"#90 work"}' > "$T/sd2/c2.task"
# shellcheck disable=SC2086  # $B is "python3 -I PATH" on purpose
out=$(env -u CLAUDE_STATUS_DIRS STATE_DIR="$T/sd1" $B sync-now 2>&1); rc=$?
check "34l sync-now reads CLAUDE_STATUS_DIRS from board.env (#219)" '[ $rc -eq 0 ] && [[ "$out" == *"Now: #90"* ]] && [ "$(agent 90)" = claude2 ]'
# #395: two Claudes, multi-number lines -> exactly 2 Now cards
printf '{"time":1,"task":"#90 #2 #91 work"}' > "$T/sd2/c2.task"
printf '{"name":"claude","time":%s,"text":"x"}' "$(date +%s)" > "$T/sd2/c1.json"
printf '{"time":1,"task":"#91 #90 x"}' > "$T/sd2/c1.task"
# shellcheck disable=SC2086  # $B is "python3 -I PATH" on purpose
out=$(env -u CLAUDE_STATUS_DIRS STATE_DIR="$T/sd1" $B sync-now 2>&1)
check "34m sync-now: first #N per task line only, 2 Claudes -> 2 Now (#395)" '[[ "$out" == *"Now: #91 #90"* ]] && [ "$($B list Now | grep -c "^#")" = 2 ]'
cp "$T/board.env.bak" "$T/board.env"; rm -r "$T/sd1" "$T/sd2"
# #107: focus sets the Agent field; board agent N NAME by hand
$B move 91 Queued >/dev/null; out=$($B focus 91 2>&1); rc=$?
check "AG1 focus sets Agent to this agent (#107)" '[ $rc -eq 0 ] && [ "$(agent 91)" = claude ] && [[ "$out" != *warning* ]]'
out=$($B agent 91 Claude2 2>&1); rc=$?
check "AG2 agent N NAME sets it by hand, any case (#107)" '[ $rc -eq 0 ] && [ "$out" = "#91: agent Claude2" ] && [ "$(agent 91)" = claude2 ]'
out=$($B agent 91 nobody 2>&1); rc=$?
check "AG3 unknown agent: warning, rc 1, unchanged (#107)" '[ $rc -eq 1 ] && [[ "$out" == *"no option '"'"'nobody'"'"'"* ]] && [ "$(agent 91)" = claude2 ]'
out=$($B agent 91 - 2>&1); rc=$?
check "AG6 agent N - clears it (#357)" '[ $rc -eq 0 ] && [ "$out" = "#91: agent cleared" ] && [ "$(agent 91)" = - ]'
out=$(FAKE_NO_AGENT=1 $B agent 91 - 2>&1); rc=$?
check "AG7 clear, no Agent field: warning, rc 1 (#357)" '[ $rc -eq 1 ] && [[ "$out" == *"no Agent field"* ]]'
# #665: ensure-agent adds an option without losing ids or card values
$B agent 91 claude2 >/dev/null
mut() { python3 -c 'import json,sys; print(sum(1 for c in json.load(open(sys.argv[1]))["calls"] if "updateProjectV2Field" in " ".join(c)))' "$STATE"; }
opts() { python3 -c 'import json,sys; print(" ".join(o["name"]+":"+o["id"] for o in json.load(open(sys.argv[1]))["agent_opts"]))' "$STATE"; }
out=$($B ensure-agent claude5 2>&1); rc=$?
check "EA1 ensure-agent adds the option, keeps ids a1 a2 and the card value (#665)" '[ $rc -eq 0 ] && [[ "$out" == *"added; 2 existing ids kept"* ]] && [[ "$(opts)" == "claude:a1 claude2:a2 claude5:n1" ]] && [ "$(agent 91)" = claude2 ]'
check "EA2 the old options keep color and description (#665)" 'python3 -c "import json,sys; o=json.load(open(sys.argv[1]))[\"agent_opts\"]; sys.exit(not (o[0][\"color\"]==\"GRAY\" and o[0][\"description\"]==\"first\" and o[1][\"color\"]==\"BLUE\"))" "$STATE"'
out=$($B agent 91 claude5 2>&1); rc=$?
check "EA3 the new option can be set on a card (#665)" '[ $rc -eq 0 ] && [ "$(agent 91)" = claude5 ]'
n=$(mut); out=$($B ensure-agent claude5 2>&1); rc=$?
check "EA4 second run: exists, no second mutation (#665)" '[ $rc -eq 0 ] && [[ "$out" == *exists* ]] && [ "$(mut)" = "$n" ]'
out=$($B ensure-agent Claude5 2>&1); rc=$?
check "EA5 name check is case-insensitive: no change (#665)" '[ "$(mut)" = "$n" ]'
out=$($B ensure-agent 'x"y' 2>&1); rc=$?
check "EA6 bad name refused, no mutation (#665)" '[ $rc -ne 0 ] && [[ "$out" == *"bad agent name"* ]] && [ "$(mut)" = "$n" ]'
out=$(FAKE_NO_AGENT=1 $B ensure-agent claude6 2>&1); rc=$?
check "EA7 no Agent field: error, no mutation (#665)" '[ $rc -ne 0 ] && [[ "$out" == *"no Agent field"* ]] && [ "$(mut)" = "$n" ]'
out=$(FAKE_DROP_IDS=1 $B ensure-agent claude6 2>&1); rc=$?
check "EA8 ids changed by GitHub: loud error (#665)" '[ $rc -ne 0 ] && [[ "$out" == *"option ids changed"* ]]'
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s.pop("agent_opts"); json.dump(s,open(sys.argv[1],"w"))' "$STATE"
$B agent 91 claude2 >/dev/null
$B agent 91 claude2 >/dev/null
$B move 91 Queued >/dev/null; out=$(FAKE_NO_AGENT=1 $B focus 91 2>&1); rc=$?
check "AG4 no Agent field: warning, focus still moves (#107)" '[ $rc -eq 0 ] && [[ "$out" == *"#91 -> Now (focus)"* && "$out" == *"warning: project has no Agent field"* && "$out" != *"Agent not set"* ]] && $B list Now | grep -q "^#91 "'
$B move 91 Queued >/dev/null; out=$(CLAUDE_AGENT=claude2 $B focus 91 2>&1)
check "AG5 CLAUDE_AGENT picks the agent (#107)" '[ "$(agent 91)" = claude2 ]'
$B move 91 Queued >/dev/null; $B move 90 Queued >/dev/null
# #83: QA watch. verify -> Verify + due row; qa-due lists due rows only.
out=$(QA_HOURS=0 $B verify 90 "search bar" --no-test t 2>&1); rc=$?
check "35 verify: card -> Verify, due row written (#83)" '[ $rc -eq 0 ] && [[ "$out" == "#90 -> Verify (QA due "* ]] && $B list Verify | grep -q "^#90 " && grep -q "^90	.*	search bar$" "$BOARD_QA"'
out=$($B verify 91 --no-test t 2>&1)
check "36 verify again later: one row per card, default 48 h (#167)" '[ $(grep -c "" "$BOARD_QA") = 2 ] && [ $(( $(awk -F"\t" "\$1==91{print \$2}" "$BOARD_QA") - $(date +%s) )) -gt 172000 ]'
# #593: lint flags an open Verify card with no QA watch row
out=$($B lint 2>&1)
check "36b lint: watched Verify cards not flagged (#593)" '[[ "$out" != *"in [Verify] with no QA watch"* ]]'
cp "$BOARD_QA" "$T/qa.keep"; grep -v "^91	" "$T/qa.keep" > "$BOARD_QA"
out=$($B lint 2>&1)
check "36c lint: unwatched Verify card flagged, watched one not (#593)" '[[ "$out" == *"#91 in [Verify] with no QA watch"* && "$out" != *"#90 in [Verify]"* ]]'
cp "$T/qa.keep" "$BOARD_QA"
$B move 91 Queued >/dev/null; $B move 91 Verify >/dev/null
check "36d plain move to Verify writes a default watch row (#593)" '[ "$(grep -c "^91	" "$BOARD_QA")" = 1 ] && [ $(( $(awk -F"\t" "\$1==91{print \$2}" "$BOARD_QA") - $(date +%s) )) -gt 172000 ]'
n=$(grep -c "" "$T/state.json"); calls_before=$(python3 -c "import json,sys; print(len(json.load(open(sys.argv[1]))[\"calls\"]))" "$STATE")
out=$($B qa-due 2>&1); rc=$?
check "37 qa-due: only due cards, no gh calls" '[ $rc -eq 0 ] && [[ "$out" == "#90 QA due"*"search bar" ]] && [[ "$out" != *"#91"* ]] && [ "$(python3 -c "import json,sys; print(len(json.load(open(sys.argv[1]))[\"calls\"]))" "$STATE")" = "$calls_before" ]'
QA_HOURS=0 $B verify 90 "again" --no-test t >/dev/null
check "38 verify same card twice: row replaced" '[ $(grep -c "^90	" "$BOARD_QA") = 1 ] && grep -q "^90	.*	again$" "$BOARD_QA"'
# #439: say(ok|problem) calls `board verify --no-test`; that call must not
# call say again (no loop). Real board, logging secretary stub.
printf '#!/bin/bash\necho "$*" >> "%s"\n' "$T/sec439.log" > "$T/sec439"; chmod +x "$T/sec439"
: > "$T/sec439.log"
SECRETARY=$T/sec439 $B verify 90 "x" --no-test "ok|problem steps posted by say" >/dev/null 2>&1; rc=$?
check "38b verify --no-test never calls secretary say (no loop, #439)" '[ $rc -eq 0 ] && [ ! -s "$T/sec439.log" ]'
$B move 90 Done --user-asked >/dev/null
check "39 move off Verify: row removed" '! grep -q "^90	" "$BOARD_QA" && grep -q "^91	" "$BOARD_QA"'
out=$(BOARD_QA=$T/missing/qa.tsv $B qa-due 2>&1); rc=$?
check "39b qa-due with no file: silent, ok" '[ $rc -eq 0 ] && [ -z "$out" ]'
# #83: status notes during the watch (every QA_NOTE_HOURS, default 24 since #167).
now=$(date +%s)
printf '70\t%s\tmid card\n71\t%s\tnew card\n' $((now + 23*3600)) $((now + 47*3600)) >> "$BOARD_QA"
out=$($B qa-due 2>&1); rc=$?
check "39c qa-due: note due at 24 h in, not before" '[ $rc -eq 0 ] && [[ "$out" == *"#70 QA note due (25 h in): mid card"* ]] && [[ "$out" != *"#71"* ]]'
out=$($B qa-noted 70 2>&1); rc=$?
check "39d qa-noted: note time saved, no longer due" '[ $rc -eq 0 ] && [[ "$($B qa-due)" != *"#70"* ]] && grep -q "^70	" "$BOARD_QA.notes"'
out=$(QA_NOTE_HOURS=0.5 $B qa-due 2>&1)
check "39e QA_NOTE_HOURS: later note due again after the interval" '[[ "$out" != *"#70"* ]] && [[ "$out" == *"#71 QA note due (1 h in)"* ]]'
out=$($B qa-noted 999 2>&1); rc=$?
check "39f qa-noted on a card not in watch: error" '[ $rc -ne 0 ] && [[ "$out" == *"not in QA watch"* ]]'
$B qa-noted 91 >/dev/null; $B move 91 Done --user-asked >/dev/null
check "39g move off Verify: note row removed too" '! grep -q "^91	" "$BOARD_QA.notes" && grep -q "^70	" "$BOARD_QA.notes"'
# #167: qa-close closes due watches still in Verify; others just drop.
$B move 90 Queued >/dev/null; $B move 91 Queued >/dev/null
QA_HOURS=0 $B verify 90 x --no-test t >/dev/null
printf '91\t%s\tanswered\n' $(( $(date +%s) - 60 )) >> "$BOARD_QA"
icomment 90 "[claude] shipped, please check"
QA_HOURS=0 $B verify 2 y --no-test t >/dev/null; icomment 2 "[claude] done"; icomment 2 "looks wrong"
out=$($B qa-close 2>&1); rc=$?
cn() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("closenotes",{}).get(sys.argv[2],""))' "$STATE" "$1"; }
check "QC6 user replied but card still in Verify: -> Queued, not closed" '[[ "$out" == *"#2 -> Queued (user replied; not closed)"* ]] && [ "$(state 2)" = OPEN ] && [ -z "$(cn 2)" ] && $B list Queued | grep -q "^#2 "'
out=$(echo "$out" | grep -v "^#2 ")
check "QC1 due in Verify: closed with [claude] note (secretary skips it), -> Done" '[ $rc -eq 0 ] && [ "$out" = "#90 -> Done (closed due to no response after 48 hours)" ] && [ "$(state 90)" = CLOSED ] && [ "$(cn 90)" = "[claude] closed due to no response after 48 hours" ] && $B list Done | grep -q "^#90 "'
check "QC2 due but moved on (user replied): row dropped, stays open" '[ "$(state 91)" = OPEN ] && [ -z "$(cn 91)" ] && ! grep -q "^9[01]	" "$BOARD_QA"'
check "QC3 not yet due: row kept" 'grep -q "^70	" "$BOARD_QA" && grep -q "^71	" "$BOARD_QA"'
out=$($B move 90 Done 2>&1); rc=$?
check "QC4 move closed issue to Done: allowed (lint sync)" '[ $rc -eq 0 ] && [ "$out" = "#90 -> Done" ]'
out=$($B move 90 Done --force 2>&1); rc=$?
check "QC5 move: unknown flag is a usage error" '[ $rc -eq 2 ]'
n=$($B add Queued "Reflection: q" | grep -o '#[0-9]*' | head -1 | tr -d '#')
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s["issues"][sys.argv[2]]["body"]="Approve?\n\n<!-- ask: yes|no -->"; json.dump(s,open(sys.argv[1],"w"))' "$STATE" "$n"
out=$($B move "$n" "Waiting on user" 2>&1); rc=$?
check "46 question only in the issue body, no comments: accepted" '[ $rc -eq 0 ]'
icomment "$n" "No thanks"
out=$($B lint 2>&1)
check "47 body question answered by a comment: lint flags it" '[[ "$out" == *"#$n in [Waiting on user] but asks nothing open"* ]]'
# #224: board add --label (run-health-checks opens P1 cards)
out=$($B add Queued "P1 health: disk failing" "why" --label P1 2>&1); rc=$?
check "48 add --label P1: issue created with by-claude and P1" '[ $rc -eq 0 ] && [[ "$out" == "Queued: #"*" P1 health: disk failing" ]] && calls | grep "^issue create" | tail -1 | grep -q -- "--label by-claude --label P1 --body \[L4\] why"'
# #412: new issues start with the opener's level tag
out=$(CLAUDE_AGENT=claude4 $B add Queued "T3" "why" 2>&1)
check "50 add as claude4: body starts [L3 claude4]" 'calls | grep "^issue create" | tail -1 | grep -q -- "--body \[L3 claude4\] why"'
out=$(BOARD_AS=L2 $B add Queued "T2" 2>&1)
check "51 BOARD_AS=L2 and no body: [L2] (added by Claude)" 'calls | grep "^issue create" | tail -1 | grep -q -- "--body \[L2\] (added by Claude)"'
out=$(BOARD_AS=L9 CLAUDE_AGENT=claude $B add Queued "T4" 2>&1)
check "52 bad BOARD_AS ignored: manager [L4]" 'calls | grep "^issue create" | tail -1 | grep -q -- "--body \[L4\] (added"'
# #414: `board tag` prints the tag scripts put on issue bodies (no gh, no config)
out=$(CLAUDE_AGENT=claude4 $B tag 2>&1)
check "53 tag as claude4: [L3 claude4]" '[ "$out" = "[L3 claude4]" ]'
out=$(BOARD_AS=L2 $B tag 2>&1)
check "54 tag with BOARD_AS=L2: [L2]" '[ "$out" = "[L2]" ]'
out=$($B tag extra 2>&1); rc=$?
check "55 tag with an extra argument: usage, rc 2" '[ $rc -eq 2 ]'
# #421: board tag LEVEL SERVICE prints the comment tag, bad shapes refused
out=$($B tag L2 support 2>&1)
check "55a tag L2 support: [L2 support] (#421)" '[ "$out" = "[L2 support]" ]'
out=$($B tag L4 router 2>&1)
check "55b tag L4 router: [L4 router]" '[ "$out" = "[L4 router]" ]'
bad=0; for w in "L5 x" "L2 Up" "L2 a;b" "l2 x" "L2 "; do read -ra a <<<"$w"; $B tag "${a[@]}" >/dev/null 2>&1; [ $? -eq 2 ] || bad=1; done
$B tag L2 "a b" >/dev/null 2>&1; [ $? -eq 2 ] || bad=1
check "55c tag with a bad level or service: rc 2" '[ $bad = 0 ]'
# #434: monitoring scripts post as [L4 MODULE], never [claude]; each
# TAG must be what `board tag L4 MODULE` prints (readers accept it)
M=$(cd "$(dirname "$0")/.." && pwd)/modules
bad=""
for f in monitoring/ssh-login-alert/post-ssh-logins.py monitoring/vpn-login-alert/post-vpn-logins.py monitoring/security-digest/post-security-digest.py monitoring/token-inventory/check-token-inventory.py monitoring/heartbeat/check-heartbeat.py monitoring/heartbeat/check-manager-session.py claude/usage/report-claude-usage.py; do
  m=$(basename "$(dirname "$f")")
  [ "$(sed -n 's/^TAG = "\(.*\)".*/\1/p' "$M/$f")" = "$($B tag L4 "$m")" ] || bad="$bad $f"
  ! grep -q '\[claude\]' "$M/$f" || bad="$bad $f:[claude]"
done
h=$M/monitoring/health-checks/run-health-checks.py
grep -qx 'BOARD_AS = "L4 health-checks"' "$h" && ! grep -q '\[claude\]' "$h" || bad="$bad $h"
check "55d monitoring scripts post as [L4 MODULE] (#434)" '[ -z "$bad" ]'
out=$($B add Queued "t" --label 2>&1); rc=$?
check "49 add --label without a value: usage, no issue" '[ $rc -ne 0 ] && ! calls | grep "^issue create" | tail -1 | grep -q -- "--title t "'
# #347: snapshot keeps the worker-ok tag through add and moves
# #456: p0-of-N label missing -> created once, then the issue
out=$($B add Queued "sub 1" --label worker-ok --label p0-of-9 2>&1); rc=$?
out2=$($B add Queued "sub 2" --label p0-of-9 2>&1); rc2=$?
check "51L missing p0-of-9: created, 2nd add sees it exists, both issues made (#456)" '[ $rc -eq 0 ] && [ $rc2 -eq 0 ] && python3 -c "import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"labels\"]==[\"p0-of-9\"] else 1)" "$STATE"'
out=$(FAKE_LABEL_FAIL=1 $B add Queued "sub 3" --label p0-of-8 2>&1); rc=$?
check "51M other label-create error: stops, no issue (#456)" '[ $rc -ne 0 ] && [[ "$out" == *"label create p0-of-8 failed"* ]] && ! calls | grep "^issue create" | tail -1 | grep -q "sub 3"'
out=$($B add Queued "worker job" --label worker-ok 2>&1)
wn=$(echo "$out" | sed -n 's/^Queued: #\([0-9]*\) .*/\1/p')
check "50s add --label worker-ok: snapshot tagged" '[ -n "$wn" ] && grep -qx "#$wn \[Queued\] worker job {worker-ok}" "$T/snap"'
out=$($B focus "$wn" 2>&1)
check "51s move (focus) keeps worker-ok, adds owner (#423)" 'grep -qx "#$wn \[Now\] worker job {claude} {worker-ok}" "$T/snap"'
# #385: a p0-of-N label becomes a {p0-of-N} snapshot tag
out=$($B add Queued "p0 sub" --label worker-ok --label p0-of-7 --label p0-of-x 2>&1)
pn=$(printf '%s' "$out" | grep -o '#[0-9]*' | head -1 | tr -d '#')
check "51p add --label p0-of-7: snapshot tagged {p0-of-7}, bad label not (#385)" '[ -n "$pn" ] && grep -qx "#$pn \[Queued\] p0 sub {worker-ok} {p0-of-7}" "$T/snap"'
# #396: verify needs How-to-test steps; they go out via secretary say.
printf '#!/bin/sh\necho "$*" > "%s/say.args"\ncat "$4" > "%s/say.body"\n[ -n "$FAKE_SAY_ERR" ] && echo "$FAKE_SAY_ERR" >&2\n[ -z "$FAKE_SAY_FAIL" ]\n' "$T" "$T" > "$T/secretary"; chmod +x "$T/secretary"
export SECRETARY=$T/secretary
$B move 91 Queued >/dev/null; : > "$BOARD_QA"
out=$($B verify 91 2>&1); rc=$?
check "V1 verify without steps: exit 2, clear error, card unmoved (#396)" '[ $rc -eq 2 ] && [[ "$out" == *"no test steps"* ]] && ! $B list Verify | grep -q "^#91 " && [ ! -s "$BOARD_QA" ]'
printf 'Open the app.\nYou see X.\n' > "$T/steps.txt"
out=$($B verify 91 note --test "$T/steps.txt" 2>&1); rc=$?
check "V2 verify --test: steps posted with ok|problem ask, card -> Verify (#396)" '[ $rc -eq 0 ] && grep -q "^say OWNER/REPO#91 -F " "$T/say.args" && grep -q "^How to test #91:" "$T/say.body" && grep -q "You see X" "$T/say.body" && grep -q "<!-- ask: ok|problem -->" "$T/say.body" && $B list Verify | grep -q "^#91 "'
$B move 91 Queued >/dev/null
out=$($B verify 91 --test-text "How to test: tap Y. <!-- ask: yes|no -->" 2>&1); rc=$?
check "V3 own heading and ask marker are kept, not doubled" '[ $rc -eq 0 ] && [ "$(grep -c "How to test" "$T/say.body")" = 1 ] && [ "$(grep -c "<!-- ask:" "$T/say.body")" = 1 ]'
$B move 91 Queued >/dev/null
out=$(FAKE_SAY_FAIL=1 $B verify 91 --test-text "tap Y" 2>&1); rc=$?
check "V4 secretary refuses the text: exit 2, card NOT moved" '[ $rc -eq 2 ] && ! $B list Verify | grep -q "^#91 "'
out=$($B verify 91 --test /nonexistent/x 2>&1); rc=$?
check "V5 unreadable --test file: exit 2" '[ $rc -eq 2 ]'
out=$($B verify 91 --test-text "   " 2>&1); rc=$?
check "V6 blank steps count as none: exit 2" '[ $rc -eq 2 ] && [[ "$out" == *"no test steps"* ]]'
# #637: PR-body steps carry the attribution footer and the worker's own Tap ok.
printf 'Open the app.\nYou see X.\n\nTap ok if it works, problem if not.\n\n---\n\U0001F916 Generated with [Claude Code](https://claude.com/claude-code)\nCo-Authored-By: Someone <a@b.c>\n' > "$T/pr.txt"
out=$($B verify 91 --test "$T/pr.txt" 2>&1); rc=$?
check "V7 PR footer and worker Tap-ok dropped, one ask line kept (#637)" '[ $rc -eq 0 ] && grep -q "You see X" "$T/say.body" && ! grep -qi "generated with\|co-authored" "$T/say.body" && [ "$(grep -c "Tap ok if it works" "$T/say.body")" = 1 ] && ! grep -q -- "^---" "$T/say.body"'
out=$($B verify 91 --bogus 2>&1); rc=$?
check "V7 unknown flag: usage, exit 2" '[ $rc -eq 2 ]'
# #410: block = label + reason + {blocked} in the snapshot at once,
# so the Stop hook stops listing the card (no 15 min wait).
H=$ROOT/modules/claude/continuous-work/keep-working-on-stop.py
hook_mine() { python3 -I -c 'import importlib.util as u,sys; s=u.spec_from_file_location("h",sys.argv[1]); h=u.module_from_spec(s); s.loader.exec_module(h); print(" ".join(l.split()[0] for l in h.split_worker(open(sys.argv[2]).read().splitlines())[0] if "[Queued]" in l))' "$H" "$T/snap"; }
$B move 91 Queued >/dev/null
check "K0 before: hook lists #91 as manager work" '[[ " $(hook_mine) " == *" #91 "* ]]'
out=$($B block 91 2>&1); rc=$?
check "K1 block without why: usage, exit 2, no label" '[ $rc -eq 2 ] && [ -z "$(labels 91)" ]'
out=$($B block 91 "  " 2>&1); rc=$?
check "K2 blank why: exit 2, no label" '[ $rc -eq 2 ] && [ -z "$(labels 91)" ]'
out=$(FAKE_SAY_FAIL=1 $B block 91 "waits on PR 5" 2>&1); rc=$?
check "K3 secretary refuses: exit 2, no label, snapshot untouched" '[ $rc -eq 2 ] && [ -z "$(labels 91)" ] && ! grep -q "^#91 .*{blocked}" "$T/snap"'
others=$(grep -v "^#91 " "$T/snap")
out=$($B block "#91" "waits on  PR 5" 2>&1); rc=$?
check "K4 block: label, reason posted, snapshot tagged (#410)" '[ $rc -eq 0 ] && [ "$out" = "#91 blocked: waits on PR 5" ] && [ "$(labels 91)" = blocked ] && grep -q "^say OWNER/REPO#91 -F " "$T/say.args" && grep -qx "Blocked: waits on PR 5" "$T/say.body" && grep -qx "#91 \[Queued\] .* {blocked}" "$T/snap"'
check "K5 after: hook no longer lists #91 (#410)" '[[ " $(hook_mine) " != *" #91 "* ]]'
$B block 91 "again" >/dev/null 2>&1
check "K6 block twice: one {blocked} tag" '[ "$(grep "^#91 " "$T/snap" | grep -o "{blocked}" | wc -l)" = 1 ]'
check "K7 other snapshot lines unchanged" '[ -n "$others" ] && [ "$(grep -v "^#91 " "$T/snap")" = "$others" ]'
# #423: every snapshot update writes the full tag set from GitHub
# (Agent + labels), so a move cannot hand a card back to the manager.
$B agent 91 claude2 >/dev/null
$B move 91 Verify >/dev/null; $B move 91 Queued >/dev/null
check "T1 move a blocked, owned card: line keeps both tags (#423)" 'grep -qx "#91 \[Queued\] .* {claude2} {blocked}" "$T/snap"'
check "T2 after the move: hook still skips #91 (#423)" '[[ " $(hook_mine) " != *" #91 "* ]]'
$B block 91 "still waits" >/dev/null 2>&1
check "T3 block after a move keeps {claude2} (#423)" 'grep -qx "#91 \[Queued\] .* {claude2} {blocked}" "$T/snap"'
sed -i "s/^#91 .*/#91 [Waiting on user] t {claude2} {blocked}/" "$T/snap"
snapshot_set_bare() { python3 -I -c 'import importlib.machinery as m,sys; b=m.SourceFileLoader("b",sys.argv[1]).load_module(); b.snapshot_set(91, "Queued")' "$ROOT/tools/board"; }
snapshot_set_bare
check "T4 no fresh labels (answered/news path): old tags kept (#423)" 'grep -qx "#91 \[Queued\] t {claude2} {blocked}" "$T/snap"'
sed -i "s/^#91 .*/#91 [Now] t {claude2} {p0-active}/" "$T/snap"; snapshot_set_bare
check "P1 no fresh labels, no P0 file: stale {p0-active} dropped (#589)" 'grep -qx "#91 \[Queued\] t {claude2}" "$T/snap"'
echo '{"card": 91}' > "$STATE_DIR/P0"; snapshot_set_bare; snapshot_set_bare; rm -f "$STATE_DIR/P0"
check "P2 no fresh labels, P0 is #91: tagged once (#589)" 'grep -qx "#91 \[Queued\] t {claude2} {p0-active}" "$T/snap"'
out=$($B add Queued "sync job" --label worker-ok 2>&1)
sn=$(echo "$out" | sed -n 's/^Queued: #\([0-9]*\) .*/\1/p')
sed -i "/^#$sn /d" "$T/snap"
out=$(BOARD_NOW="echo $sn claude2" $B sync-now 2>&1)
check "T5 sync-now: new card's line gets {owner} {worker-ok} (#423)" '[ -n "$sn" ] && grep -qx "#$sn \[Now\] sync job {claude2} {worker-ok}" "$T/snap"'
# #418: card bodies get the same path links as secretary comments
out=$(LINK_REPO=O/P $B add Queued "t56" "see wiki/lessons.md and \`tools/board\` now" 2>&1)
check "56 add: wiki/ and tools/ paths in the body become links" 'calls | grep "^issue create" | tail -1 | grep -qF -- "[wiki/lessons.md](https://github.com/O/P/blob/main/wiki/lessons.md) and [\`tools/board\`](https://github.com/O/P/blob/main/tools/board) now"'
out=$(LINK_REPO=O/P $B add Queued "t57" "no such wiki/nope.md here" 2>&1)
check "57 add: a path that is not in the checkout stays plain" 'calls | grep "^issue create" | tail -1 | grep -qF -- "--body [L4] no such wiki/nope.md here"'
out=$($B add Queued "t58" "see wiki/lessons.md" 2>&1)
check "58 add: LINK_REPO empty -> body unchanged" 'calls | grep "^issue create" | tail -1 | grep -qF -- "--body [L4] see wiki/lessons.md"'
out=$(echo "see wiki/lessons.md" | LINK_REPO=O/P python3 -I "$ROOT/tools/link_paths.py")
check "59 link_paths filter (deploy-main uses it)" '[ "$out" = "see [wiki/lessons.md](https://github.com/O/P/blob/main/wiki/lessons.md)" ]'
# #417: board ensure TITLE -> number of the open card with that
# title; none -> a new by-claude card in Queued, number only.
before=$(python3 -c 'import json,sys;print(len(json.load(open(sys.argv[1]))["issues"]))' "$STATE")
n1=$($B ensure "Deep GitHub  review" 2>&1); rc=$?
check "E1 ensure new: prints only the new number" '[ $rc -eq 0 ] && [ "$n1" = $((before + 1)) ] && [ "$(title "$n1")" = "Deep GitHub review" ] && [ "$(raw "$n1")" = Queued ]'
check "E2 ensure new: by-claude, tagged, body says why" 'calls | grep "^issue create" | tail -1 | grep -q -- "--label by-claude --label manager --body \[L4\] Task line with no issue (#417)."'
check "E2b ensure new as manager: --label manager (#901)" 'calls | grep "^issue create" | tail -1 | grep -q -- "--label by-claude --label manager --body"'
n2=$($B ensure "Deep GitHub review" 2>&1)
nissues() { python3 -c 'import json,sys;print(len(json.load(open(sys.argv[1]))["issues"]))' "$STATE"; }
check "E3 ensure again: same card, no new issue" '[ "$n2" = "$n1" ] && [ "$(nissues)" = "$n1" ]'
$B move "$n1" Done --user-asked >/dev/null 2>&1
n3=$($B ensure "Deep GitHub review" 2>&1)
check "E4 closed card: ensure opens a new one" '[ "$n3" = $((n1 + 1)) ]'
out=$($B ensure "" 2>&1); rc=$?
check "E5 ensure empty title: usage, exit 2" '[ $rc -eq 2 ]'
# #901: a worker's ensure makes no manager label; a reuse relabels nothing
nw=$(CLAUDE_AGENT=claude3 $B ensure "Worker line 901" 2>&1)
check "E2c ensure new as claude3: no manager label (#901)" 'calls | grep "^issue create" | tail -1 | grep -q -- "--label by-claude --body" && ! calls | grep "^issue create" | tail -1 | grep -q manager'
nc=$(calls | wc -l); $B ensure "Worker line 901" >/dev/null 2>&1
check "E2d ensure reuse: no create, no edit (#901)" '! calls | tail -n +$((nc+1)) | grep -qE "^issue (create|edit)"'
# #598: ensure never reuses a card in Verify/Parked/Waiting on user
nv=$($B ensure "Verify twin line" 2>&1)
$B move "$nv" Verify >/dev/null 2>&1 || $B verify "$nv" --no-test t >/dev/null 2>&1
nv2=$($B ensure "Verify twin line" 2>&1)
check "E6 ensure: only match in Verify -> new Queued card (#598)" '[ "$(raw "$nv")" = Verify ] && [ "$nv2" = $((nv + 1)) ] && [ "$(raw "$nv2")" = Queued ]'
nv3=$($B ensure "Verify twin line" 2>&1)
check "E7 ensure: the Queued match is reused (#598)" '[ "$nv3" = "$nv2" ]'
$B move "$nv2" "Pending approval" >/dev/null 2>&1
nv4=$($B ensure "Verify twin line" 2>&1)
check "E8 ensure: Pending approval match skipped too (#598)" '[ "$(raw "$nv2")" = "Pending approval" ] && [ "$nv4" != "$nv" ] && [ "$nv4" != "$nv2" ]'
# lint: a task line naming a card that is not in Now (old "updated")
out=$(LINT_DAYS=100000 BOARD_NOW="echo $nv claude" $B lint 2>&1)
check "E9 lint: task line names a Verify card -> warned (#598)" '[[ "$out" == *"#$nv named by a task line but in [Verify], not Now"* ]]'
out=$(LINT_DAYS=100000 BOARD_NOW="echo $nv4 claude" $B focus "$nv4" >/dev/null 2>&1; LINT_DAYS=100000 BOARD_NOW="echo $nv4 claude" $B lint 2>&1)
check "E10 lint: a line naming a Now card is not warned (#598)" '[[ "$out" != *"named by a task line"* ]]'
# #568: a twin card board ensure made from a reworded task line
# (stub body, by-claude, only Claude's comments) may close; a card
# the user commented on, or with a real body, still may not.
ns=$($B ensure "Twin of a reworded line" 2>&1)
icomment "$ns" "[claude] Status: working."
out=$($B move "$ns" Done 2>&1); rc=$?
check "S1 #568 unused ensure stub: Done closes it" '[ $rc -eq 0 ] && [ "$out" = "#$ns -> Done" ] && [ "$(state "$ns")" = CLOSED ]'
ns=$($B ensure "Twin the user answered" 2>&1)
icomment "$ns" "Keep this one please"
out=$($B move "$ns" Done 2>&1); rc=$?
check "S2 #568 stub with a user comment: refused, open" '[ $rc -ne 0 ] && [ "$(state "$ns")" = OPEN ] && [[ "$out" == *"is open: use"* ]]'
nr=$($B add Queued "Real card" "Build the thing" 2>&1); nr=${nr#*#}; nr=${nr%% *}
out=$($B move "$nr" Done 2>&1); rc=$?
check "S3 #568 by-claude card with a real body: refused" '[ $rc -ne 0 ] && [ "$(state "$nr")" = OPEN ]'
ns=$($B ensure "Stub the user took over" 2>&1)
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); s["issues"][sys.argv[2]]["labels"]=[]; json.dump(s,open(sys.argv[1],"w"))' "$STATE" "$ns"
out=$($B move "$ns" Done 2>&1); rc=$?
check "S4 #568 stub body without by-claude: refused" '[ $rc -ne 0 ] && [ "$(state "$ns")" = OPEN ]'
# #455: Pending approval (plan 450): no open question needed, lint
# never flags it (not "asks nothing", not stale), news does not move it.
np=$($B ensure "Install TOTP helper" 2>&1)
icomment "$np" "[claude] Needs: gsu (no question here)"
out=$($B move "$np" "Pending approval" 2>&1); rc=$?
check "PA1 move to Pending approval without a question: accepted" '[ $rc -eq 0 ] && [ "$(head -n 1 <<<"$out")" = "#$np -> Pending approval" ] && $B list "Pending approval" | grep -q "^#$np \[Pending approval\]"'
# #683: the move says what stages the plan. A throwaway repo with an
# origin: steps file on origin/main, only in the work tree, or none.
QR=$T/qrepo; git init -q --bare "$T/qorigin.git"; git init -q -b main "$QR"
qg() { git -C "$QR" -c user.name=t -c user.email=t@x "$@"; }
mkdir -p "$QR/wiki/queue"; printf '# x\n/bin/true\n' > "$QR/wiki/queue/$np.steps"
qg remote add origin "$T/qorigin.git"; qg add -A; qg commit -qm s; qg push -q origin HEAD:main; qg fetch -q
$B move "$np" Queued >/dev/null
out=$(BOARD_QUEUE_REPO=$QR $B move "$np" "Pending approval" 2>&1); rc=$?
check "PA1q #683 steps on main: 'queue-ask will stage it'" '[ $rc -eq 0 ] && [[ "$out" == *"#$np: wiki/queue/$np.steps is on main: queue-ask will stage it"* ]]'
qg rm -q "wiki/queue/$np.steps"; qg commit -qm r; qg push -q origin HEAD:main; qg fetch -q
mkdir -p "$QR/wiki/queue"; printf '# x\n/bin/true\n' > "$QR/wiki/queue/$np.steps"
$B move "$np" Queued >/dev/null
out=$(BOARD_QUEUE_REPO=$QR $B move "$np" "Pending approval" 2>&1)
check "PA1r #683 steps only in the work tree: 'not on origin/main yet'" '[[ "$out" == *"is not on origin/main yet: merge its PR"* ]] && [[ "$out" != *"is on main"* ]]'
rm "$QR/wiki/queue/$np.steps"; $B move "$np" Queued >/dev/null
out=$(BOARD_QUEUE_REPO=$QR $B move "$np" "Pending approval" 2>&1)
check "PA1n #683 no steps file: 'not a gsu card'" '[[ "$out" == *"no wiki/queue/$np.steps: not a gsu card"* ]]'
check "PA1s #460 move to Pending approval: snapshot line shows it" 'grep -qx "#$np \[Pending approval\] .*" "$T/snap"'
out=$(LINT_DAYS=0 $B lint 2>&1)
check "PA2 lint: Pending approval card neither 'asks nothing' nor stale" '[[ "$out" != *"#$np "* ]]'
comment "$np" "When does this run?"
out=$($B news 2>&1)
check "PA3 news: user comment on a Pending card leaves it there" '[[ "$out" == *"#$np comment: When does this run?"* && "$out" != *"#$np comment:"*"moved"* ]] && $B list "Pending approval" | grep -q "^#$np "'
out=$($B list Now "Pending approval" 2>&1); rc=$?
check "PA4 list Now + Pending approval: card listed once" '[ $rc -eq 0 ] && [ "$(echo "$out" | grep -c "^#$np ")" = 1 ]'
out=$(FAKE_OLD_OPTS=1 $B list Verify "Pending approval" 2>/dev/null); rc=$?
err=$(FAKE_OLD_OPTS=1 $B list Verify "Pending approval" 2>&1 >/dev/null)
check "PA5 board without the option: list skips it, warns, exit 0" '[ $rc -eq 0 ] && [[ "$err" == *"no status '"'"'Pending approval'"'"' on this board, skipped"* ]] && [[ "$out" != *"Pending approval"* ]]'
out=$($B list Nope Nada 2>&1); rc=$?
check "PA6 list: only unknown names -> the usual error, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *"unknown status '"'"'Nope'"'"'"* ]]'
# #491: qa-note = say, then mark; a refused say marks nothing.
printf '92\t%s\tnote card\n' $((now + 47*3600)) >> "$BOARD_QA"; printf 'status\n' > "$T/note.txt"
out=$($B qa-note 92 -F "$T/note.txt" 2>&1); rc=$?
check "QN1 qa-note: say called with the file, card marked noted" '[ $rc -eq 0 ] && grep -q "^say OWNER/REPO#92 -F $T/note.txt" "$T/say.args" && grep -q "^92	" "$BOARD_QA.notes"'
$B qa-noted 92 >/dev/null; sed -i '/^92\t/d' "$BOARD_QA.notes"
out=$(FAKE_SAY_FAIL=1 $B qa-note 92 -F "$T/note.txt" 2>&1); rc=$?
check "QN2 qa-note: say fails -> rc != 0, not marked (#491)" '[ $rc -ne 0 ] && [[ "$out" == *"refused"* ]] && ! grep -q "^92	" "$BOARD_QA.notes"'
out=$(FAKE_SAY_FAIL=1 FAKE_SAY_ERR="refused: would hide the open question on #92 (its buttons); x" $B qa-note 92 -F "$T/note.txt" 2>&1); rc=$?
check "QN4 qa-note: open ask refusal -> marked noted, rc 0 (#666)" '[ $rc -eq 0 ] && [[ "$out" == "#92: open ask still shown; marked noted" ]] && grep -q "^92	" "$BOARD_QA.notes"'
sed -i '/^92\t/d' "$BOARD_QA.notes"
out=$(FAKE_SAY_FAIL=1 FAKE_SAY_ERR="refused: something else" $B qa-note 92 -F "$T/note.txt" 2>&1); rc=$?
check "QN5 qa-note: other refusal -> rc 1+, not marked (#666)" '[ $rc -ne 0 ] && ! grep -q "^92	" "$BOARD_QA.notes"'
out=$($B qa-note 999 -F "$T/note.txt" 2>&1); rc=$?
check "QN3 qa-note on a card not in watch: error, nothing said" '[ $rc -ne 0 ] && [[ "$out" == *"not in QA watch"* ]]'
# #688: qa-note keeps an open ask marker (the secretary refuses to hide it)
printf 'status\n' > "$T/note.txt"; cp "$T/note.txt" "$T/note.keep"
out=$($B qa-note 92 -F "$T/note.txt" 2>&1)
check "QN4 no open ask: text unchanged" '[ "$(cat "$T/say.body")" = status ]'
$B qa-noted 92 >/dev/null; sed -i '/^92\t/d' "$BOARD_QA.notes"
icomment 92 "[claude] Which? <!-- ask: a|b -->"
out=$($B qa-note 92 -F "$T/note.txt" 2>&1); rc=$?
check "QN5 open ask: marker appended, post works" '[ $rc -eq 0 ] && [ "$(cat "$T/say.body")" = "$(printf "status\n<!-- ask: a|b -->")" ] && grep -q "^92	" "$BOARD_QA.notes"'
check "QN6 the user file is not changed" 'cmp -s "$T/note.txt" "$T/note.keep"'
$B qa-noted 92 >/dev/null; sed -i '/^92\t/d' "$BOARD_QA.notes"
printf 'status\n<!-- ask: a|b -->\n' > "$T/note2.txt"
out=$($B qa-note 92 -F "$T/note2.txt" 2>&1)
check "QN7 file has a marker: not doubled" '[ "$(grep -c "<!-- ask:" "$T/say.body")" = 1 ]'
# #1046: never read the live routes.db; the tests below name their own
export ROUTE_DB=$T/no-routes.db
# #613: is-open (tools/doing gate) with its own fake gh
printf '#!/bin/sh\ncase "$3" in 5) echo OPEN;; 6) echo CLOSED;;\n 7) echo "Could not resolve to an issue" >&2; exit 1;;\n *) echo "HTTP 502" >&2; exit 1;; esac\n' > "$T/gh613"; chmod +x "$T/gh613"
r=""; for n in 5 6 7 8; do GH=$T/gh613 $B is-open $n 2>/dev/null; r="$r$?"; done; out=$r
check "IO1 is-open: open 0, closed 1, missing 1, gh error 3 (#613)" '[ "$r" = 0113 ]'
# #818: --manager: 4 for a worker's card (live label or snapshot Agent)
printf '#!/bin/sh\ncase "$3" in 9) echo "OPEN P1 worker-ok";; 8) echo "HTTP 502" >&2; exit 1;; 11|13|14) echo "OPEN blocked";; *) echo "OPEN P1";; esac\n' > "$T/gh818"; chmod +x "$T/gh818"
printf '#10 [Queued] w {claude2}\n#11 [Now] m {claude} {blocked}\n#12 [Queued] worker-ok in title {claude}\n#14 [Queued] b {claude3} {blocked}\n' > "$T/snap818"
r=""; for a in "9" "9 --manager" "10 --manager" "11 --manager" "12 --manager" "8 --manager" "5 --bogus"; do
  read -ra args <<< "$a"
  BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open "${args[@]}" >/dev/null 2>&1; r="$r$?"; done; out=$r
check "IO2 #818 is-open --manager: label 4, Agent claudeN 4, else 0; gh error 3" '[ "${r:0:6}" = 044003 ] && [ "${r:6}" != 0 ] && [ "${r:6}" != 4 ]'
# #818 addendum (#703): blocked (live label) and Agent not {claude} -> 4
o13=$(BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open 13 --manager 2>/dev/null); r13=$?
o14=$(BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open 14 --manager 2>/dev/null); r14=$?
o9=$(BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open 9 --manager 2>/dev/null)
o11=$(BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open 11 --manager 2>/dev/null)
BOARD_SNAPSHOT=$T/snap818 GH=$T/gh818 $B is-open 13 >/dev/null 2>&1; r13p=$?
out="13:$r13/$o13 14:$r14/$o14 9:$o9 11:$o11 13p:$r13p"
check "IO3 #818 blocked, no Agent: 4 blocked; {claude}: 0; claudeN: worker-ok; no --manager: 0" '[ "$out" = "13:4/blocked 14:4/worker-ok 9:worker-ok 11: 13p:0" ]'
# #838 (opt-out, #830): manager label or {claude} -> 0; Queued, no label -> 4
printf '#!/bin/sh\ncase "$3" in 21|24) echo "OPEN manager";; 25) echo "OPEN manager blocked";; *) echo "OPEN P2";; esac\n' > "$T/gh838"; chmod +x "$T/gh838"
printf '#20 [Queued] w\n#21 [Queued] m\n#22 [Now] mine\n#23 [Queued] c {claude}\n#24 [Queued] both {claude3}\n#25 [Queued] mb\n' > "$T/snap838"
r=""; for n in 20 21 22 23 24 25 26; do BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open $n --manager >/dev/null 2>&1; r="$r$?"; done
o20=$(BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 20 --manager 2>/dev/null)
BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 20 >/dev/null 2>&1; r20p=$?
out="$r $o20 $r20p"
check "IO4 #838 --manager: Queued no label 4, manager label 0, Now 0, {claude} 0, label beats claudeN, blocked+label 0, unlisted 0" '[ "$out" = "4000000 worker-ok 0" ]'
# #1046: a routes.db row (any state) refuses the manager's gate, even with label manager
python3 -I -c "
import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
c.execute('CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER, pid INTEGER, state TEXT, pr TEXT)')
c.execute(\"INSERT INTO routes VALUES(21,'claude4',0,0,'review',NULL)\")
c.commit()" "$T/routes1046.db"
o21=$(ROUTE_DB=$T/routes1046.db BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 21 --manager 2>/dev/null); r21=$?
ROUTE_DB=$T/routes1046.db BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 21 >/dev/null 2>&1; r21p=$?
BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 21 --manager >/dev/null 2>&1; r21n=$?
ROUTE_DB=$T/routes1046.db BOARD_SNAPSHOT=$T/snap838 GH=$T/gh838 $B is-open 22 --manager >/dev/null 2>&1; r22=$?
out="$r21/$o21 $r21p $r21n $r22"
check "IO5 #1046 --manager with a route row: 4 routed to claude4; no --manager 0; no db 0; other card 0" '[ "$out" = "4/routed to claude4 0 0 0" ]'
# #596: add -F FILE reads the body; a lone path is refused
printf 'Body from a file\nline two\n' > "$T/body596.txt"
out=$($B add Queued "T596 file" -F "$T/body596.txt" 2>&1); rc=$?
check "AF1 add -F: body is the file content (#596)" '[ $rc -eq 0 ] && python3 -c "import json,sys; b=[i[\"body\"] for i in json.load(open(sys.argv[1]))[\"issues\"].values() if i[\"title\"]==\"T596 file\"][0]; sys.exit(0 if \"Body from a file\" in b and \"/body596\" not in b else 1)" "$STATE"'
out=$($B add Queued "T596 path" "/tmp/x/card-nit.md" 2>&1); rc=$?
check "AF2 add: lone path BODY refused, no card (#596)" '[ $rc -ne 0 ] && [[ "$out" == *"use -F FILE"* ]] && ! grep -q "T596 path" "$STATE"'
# literal ~ on purpose: the board must refuse it unexpanded
# shellcheck disable=SC2088
out=$($B add Queued "T596 home" "~/notes.md" 2>&1); rc=$?
check "AF3 add: ~ path BODY refused (#596)" '[ $rc -ne 0 ] && [[ "$out" == *"use -F FILE"* ]]'
out=$($B add Queued "T596 sentence" "See /etc/hosts for the fix" 2>&1); rc=$?
check "AF4 add: sentence containing a path accepted (#596)" '[ $rc -eq 0 ] && grep -q "T596 sentence" "$STATE"'
out=$($B add Queued "T596 both" "text" -F "$T/body596.txt" 2>&1); rc=$?
check "AF5 add: BODY and -F together = usage error (#596)" '[ $rc -ne 0 ] && ! grep -q "T596 both" "$STATE"'
out=$($B add Queued "T596 missing" -F "$T/nope.txt" 2>&1); rc=$?
check "AF6 add -F missing file: error, no card (#596)" '[ $rc -ne 0 ] && [[ "$out" == *"cannot read"* ]] && ! grep -q "T596 missing" "$STATE"'
# #655: adding "(part of #P)" takes worker-ok off #P and posts one note there
out=$($B add Queued "T655 parent" --label worker-ok 2>&1); par=$(printf '%s' "$out" | grep -o '#[0-9]*' | head -1 | tr -d '#')
out=$($B add Queued "T655 other" --label worker-ok 2>&1); oth=$(printf '%s' "$out" | grep -o '#[0-9]*' | head -1 | tr -d '#')
rm -f "$T/say.args"
out=$($B add Queued "T655 phase A (part of #$par)" --label worker-ok 2>&1); rc=$?
check "PO1 add (part of #P): worker-ok off #P, one note on #P (#655)" '[ $rc -eq 0 ] && [[ "$(labels $par)" != *worker-ok* ]] && grep -q "^say OWNER/REPO#$par -F " "$T/say.args" && grep -q "worker-ok removed" "$T/say.body"'
check "PO2 the new sub-card keeps its own worker-ok; an unrelated card too" '[[ "$(labels $((oth+1)))" == *worker-ok* ]] && [[ "$(labels $oth)" == *worker-ok* ]]'
rm -f "$T/say.args"
out=$($B add Queued "T655 phase B (part of #$par)" 2>&1); rc=$?
check "PO3 second sub-card: no second note (worker-ok already gone) (#655)" '[ $rc -eq 0 ] && [ ! -e "$T/say.args" ]'
out=$($B add Queued "T655 no marker" --label worker-ok 2>&1)
check "PO4 a title without the marker touches nobody" '[[ "$(labels $oth)" == *worker-ok* ]]'
out=$(FAKE_SAY_FAIL=1 $B add Queued "T655 phase C (part of #$oth)" 2>&1); rc=$?
check "PO5 note refused: card still made (exit 0), warns (#655)" '[ $rc -eq 0 ] && [[ "$out" == *"do it by hand"* ]] && grep -q "T655 phase C" "$STATE"'
# #678: qa-backfill gives unwatched Verify cards a watch row
nof() { printf '%s' "$1" | grep -o '#[0-9]*' | head -1 | tr -d '#'; }
w=$(nof "$($B add Queued "T678 watched" 2>&1)"); $B move "$w" Verify >/dev/null 2>&1
s=$(nof "$($B add Verify "T678 has steps" 2>&1)")
icomment "$s" "[L4] How to test #$s:
1. Open it."
x=$(nof "$($B add Verify "T678 no steps" 2>&1)")
icomment "$x" "[claude] shipped in PR 9"
row_w=$(grep "^$w	" "$BOARD_QA"); cp "$BOARD_QA" "$T/qa.678"
rm -f "$T/say.args"
out=$($B qa-backfill --dry-run 2>&1); rc=$?
check "QB1 dry-run: lists both, writes nothing, posts nothing (#678)" '[ $rc -eq 0 ] && [[ "$out" == *"#$s would get a QA watch"*"has test steps"* && "$out" == *"#$x would get a QA watch"*"would post test steps"* && "$out" != *"#$w "* ]] && cmp -s "$BOARD_QA" "$T/qa.678" && [ ! -e "$T/say.args" ]'
# appending fake secretary: every post is one line (the shared one overwrites)
printf '#!/bin/sh\necho "$*" >> "%s/say678.log"\ncat "$4" > "%s/say.body"\n' "$T" "$T" > "$T/sec678"; chmod +x "$T/sec678"
out=$(SECRETARY=$T/sec678 $B qa-backfill 2>&1); rc=$?
check "QB2 card with a watch: row untouched (#678)" '[ $rc -eq 0 ] && [ "$(grep "^$w	" "$BOARD_QA")" = "$row_w" ] && [[ "$out" != *"#$w "* ]]'
check "QB3 cards without a watch get one row, due in 48 h (#678)" '[ "$(grep -c "^$s	" "$BOARD_QA")" = 1 ] && [ "$(grep -c "^$x	" "$BOARD_QA")" = 1 ] && [ $(( $(awk -F"\t" -v n=$x "\$1==n{print \$2}" "$BOARD_QA") - $(date +%s) )) -gt 172000 ]'
check "QB4 steps posted only where none existed, with ok|problem (#678)" '[ "$(grep -c "" "$T/say678.log")" = 1 ] && grep -q "^say OWNER/REPO#$x -F " "$T/say678.log" && grep -q "^How to test #$x:" "$T/say.body" && grep -q "<!-- ask: ok|problem -->" "$T/say.body"'
rm -f "$T/say.args"; out=$($B qa-backfill 2>&1)
check "QB5 second run: nothing to do, nothing posted (#678)" '[[ "$out" == "qa-backfill: 0 card(s)" ]] && [ ! -e "$T/say.args" ]'
y=$(nof "$($B add Verify "T678 refused" 2>&1)")
out=$(FAKE_SAY_FAIL=1 $B qa-backfill 2>&1); rc=$?
check "QB6 post refused: exit 2, no row written (#678)" '[ $rc -eq 2 ] && ! grep -q "^$y	" "$BOARD_QA"'
out=$($B move "$w" Queued 2>&1; $B move "$w" Verify 2>&1)
check "QB7 move N Verify warns: use board verify (#678)" '[[ "$out" == *"warning: use '\''board verify $w --test FILE'\''"* ]]'
out=$($B move "$w" Queued 2>&1)
check "QB8 move to another column: no warning" '[[ "$out" != *warning* ]]'
# #786: log issues (REFLECTION_ISSUE, SIGNALS_ISSUE) are not cards
lg=$(nof "$($B add Verify "T786 log issue" 2>&1)")
lg2=$(nof "$($B add Verify "T786 signals log" 2>&1)")
ok=$(nof "$($B add Verify "T786 real card" 2>&1)")
printf 'REFLECTION_REPO=OWNER/REPO\nREFLECTION_ISSUE=OWNER/REPO#%s\nSIGNALS_ISSUE=OWNER/REPO#%s\n' "$lg" "$lg2" > "$T/refl.env"
out=$(REFLECT_ENV=$T/refl.env $B qa-backfill --dry-run 2>&1)
check "LG1 backfill skips both log issues, keeps real card (#786)" '[[ "$out" != *"#$lg "* && "$out" != *"#$lg2 "* && "$out" == *"#$ok would"* ]]'
# #1002: lint skips log issues; sibling-step titles are not duplicates
out=$(REFLECT_ENV=$T/refl.env LINT_DAYS=100000 $B lint 2>&1)
check "LI1 lint: log issue in Verify not flagged, real unwatched card is (#1002)" '[[ "$out" != *"#$lg in [Verify]"* && "$out" != *"#$lg2 in [Verify]"* && "$out" == *"#$ok in [Verify] with no QA watch"* ]]'
$B add Queued "X1002 (step 2, part of #237)" >/dev/null; $B add Queued "Y1002 (step 4, part of #237)" >/dev/null
$B add Queued "Zq1002 1/2: tt" >/dev/null; $B add Queued "Zq1002 2/2: tt" >/dev/null
$B add Queued "UX check failed: aa1002 (live app)" >/dev/null; $B add Queued "UX check failed: bb1002 (live app)" >/dev/null
$B add Queued "P1 health: status-now failing 1002" >/dev/null; $B add Queued "P1 health: status-now failing 1002" >/dev/null
out=$(LINT_DAYS=100000 $B lint 2>&1)
check "LI2 lint: same 'part of #N' steps are no pair (#1002)" '[[ "$out" != *"X1002"* ]]'
check "LI3 lint: differing N/M counters are no pair (#1002)" '[[ "$out" != *"Zq1002"* ]]'
check "LI4 lint: UX check pairs are no pair (#1002)" '[[ "$out" != *"aa1002"* ]]'
check "LI5 lint: identical titles are still a pair (#1002)" '[[ "$out" == *"may be duplicates"*"failing 1002"*"failing 1002"* ]]'
out=$(REFLECT_ENV=$T/refl.env $B qa-backfill 2>&1)
check "LG2 backfill: no QA row for log issues (#786)" '! grep -q "^$lg	" "$BOARD_QA" && ! grep -q "^$lg2	" "$BOARD_QA" && grep -q "^$ok	" "$BOARD_QA"'
printf '%s\t%s\tbackfill\n' "$lg" $(( $(date +%s) - 60 )) >> "$BOARD_QA"
out=$(REFLECT_ENV=$T/refl.env $B qa-close 2>&1)
check "LG3 qa-close: log issue stays open, row dropped (#786)" '[ "$(state $lg)" = OPEN ] && ! grep -q "^$lg	" "$BOARD_QA" && [[ "$out" != *"#$lg -> "* ]]'
o2=$(nof "$($B add Verify "T786 other repo" 2>&1)")
printf 'REFLECTION_ISSUE=OTHER/REPO#%s\n' "$o2" > "$T/refl2.env"
out=$(REFLECT_ENV=$T/refl2.env $B qa-backfill --dry-run 2>&1)
check "LG4 env names another repo: no skip (#786)" '[[ "$out" == *"#$o2 would"* ]]'
# #837: move skips close/reopen when the issue already is in that state.
n1=$($B add Queued "Skip reopen" 2>&1 | sed -n 's/.*#\([0-9]*\) .*/\1/p' | head -1)
: > /dev/null
before=$(calls | grep -c "^issue reopen")
$B move "$n1" Verify >/dev/null 2>&1
check "SR1 open issue moved to Verify: no issue reopen call (#837)" '[ "$(calls | grep -c "^issue reopen")" = "$before" ] && [ "$(state $n1)" = OPEN ]'
before=$(calls | grep -c "^issue close")
$B move "$n1" Done --user-asked >/dev/null 2>&1
check "SR2 open -> Done: one issue close call" '[ "$(calls | grep -c "^issue close")" = $((before+1)) ] && [ "$(state $n1)" = CLOSED ]'
before=$(calls | grep -c "^issue close")
$B move "$n1" Done --user-asked >/dev/null 2>&1
check "SR3 closed -> Done again: no second close call" '[ "$(calls | grep -c "^issue close")" = "$before" ]'
before=$(calls | grep -c "^issue reopen")
$B move "$n1" Queued >/dev/null 2>&1
check "SR4 closed -> Queued: reopened (one call)" '[ "$(calls | grep -c "^issue reopen")" = $((before+1)) ] && [ "$(state $n1)" = OPEN ]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
