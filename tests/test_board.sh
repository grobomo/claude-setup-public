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
elif a[:2] == ["label", "create"] and a[2] == "by-claude":  # #3444
    if os.environ.get("FAKE_BYCLAUDE_FAIL"): print("boom", file=sys.stderr); json.dump(st, open(S, "w")); sys.exit(1)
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
elif a[:2] == ["issue", "list"]:  # #1641: twin check reads open issues
    out = json.dumps([{"number": int(n), "title": v.get("title", ""), "body": v.get("body", "")}
                      for n, v in st["issues"].items() if v.get("state", "OPEN") == "OPEN"])
elif a[:2] == ["issue", "edit"] and "--add-label" in a:  # #410
    st["issues"].setdefault(a[2], {"state": "OPEN"}).setdefault("labels", []).append(arg("--add-label"))
elif a[:2] == ["issue", "edit"] and "--remove-label" in a:  # #655
    l = st["issues"].setdefault(a[2], {"state": "OPEN"}).setdefault("labels", [])
    if arg("--remove-label") in l: l.remove(arg("--remove-label"))
elif a[:2] == ["issue", "view"] and "labels" in a:  # #655: --jq .labels[].name
    out = "\n".join(st["issues"].get(a[2], {}).get("labels", []))
elif a[:2] == ["issue", "edit"]: st["issues"].setdefault(a[2], {"state": "OPEN"})["title"] = arg("--title")
elif a[:2] == ["issue", "close"]:
    if os.environ.get("FAKE_CLOSE_FAIL"): print("close refused", file=sys.stderr); sys.exit(1)  # #2990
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
check "27b #2999 adopt worker-ok issue: no manager label" '[ "$out" = "#9901 -> Queued (adopted)" ] && ! labels 9901 | grep -q manager'
mkiss 9904 blocked; out=$($B adopt 9904 2>&1)
check "27b2 #1499 adopt blocked issue: held already, no label added" '[ "$out" = "#9904 -> Queued (adopted)" ] && [ "$(labels 9904)" = blocked ]'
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
# #1424 (S2 of 0124): ASSIGNMENT_SOURCE=routes keeps a card in Now while routes.db has a running row
export ROUTE_DB=$T/routes.db
python3 -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER, pid INTEGER, state TEXT, pr TEXT, st INTEGER DEFAULT 0, miss INTEGER DEFAULT 0)"); c.execute("INSERT INTO routes(card,worker,started,pid,state) VALUES(91,\"claude2\",1,0,\"running\")"); c.execute("INSERT INTO routes(card,worker,started,pid,state) VALUES(90,\"claude3\",1,0,\"review\")"); c.commit()' "$ROUTE_DB"
: > "$T/now.txt"; $B focus 90 >/dev/null
out=$(ASSIGNMENT_SOURCE=tasklines $B sync-now 2>&1)
check "1424a default (tasklines): a running row alone keeps nothing in Now" '[[ "$out" == *"Now: (empty)"* ]]'
out=$(ASSIGNMENT_SOURCE=routes $B sync-now 2>&1)
check "1424b routes: killed after route-start insert, no task line: next sync-now repairs Now (#1424)" '[[ "$out" == *"#91 -> Now (focus)"* && "$out" == *"Now: #91"* ]] && [ "$(agent 91)" = claude2 ]'
out=$(ASSIGNMENT_SOURCE=routes $B sync-now 2>&1)
check "1424c routes: again, nothing moves; review row (#90) not kept" '[ "$out" = "Now: #91" ]'
printf '91 claude\n' > "$T/now.txt"
out=$(ASSIGNMENT_SOURCE=routes $B sync-now 2>&1)
check "1424d routes: a task line naming the same card changes nothing" '[ "$out" = "Now: #91" ]'
: > "$T/now.txt"
out=$(env -u ASSIGNMENT_SOURCE $B sync-now 2>&1)
check "4493 default (variable unset) is routes: a running row keeps its card in Now" '[ "$out" = "Now: #91" ]'
# #4762: a review row (PR open, worker busy elsewhere) keeps its card in Now
$B promote 90 >/dev/null; : > "$T/now.txt"
out=$(env -u ASSIGNMENT_SOURCE $B sync-now 2>&1)
check "4762a review row: card stays in Now past the grace, no task line" '[[ "$out" != *"#90 ->"* ]] && $B list Now | grep -q "^#90 " && $B list Now | grep -q "^#91 "'
out=$(ASSIGNMENT_SOURCE=tasklines $B sync-now 2>&1)
check "4762b rollback (tasklines): the review row no longer holds it" '[[ "$out" == *"#90 -> "* ]]'
: > "$T/now.txt"; rm -f "$ROUTE_DB"
out=$(ASSIGNMENT_SOURCE=routes $B sync-now 2>&1)
check "1424e routes: db missing -> task lines decide (Now emptied, no crash)" '[[ "$out" == *"Now: (empty)"* ]]'
unset ROUTE_DB
# Sections 2..3 live in lib/board-parts (#1048, shellcheck memory).
# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$(dirname "$0")/lib/board-parts/part2.sh"
# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$(dirname "$0")/lib/board-parts/part3.sh"
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
