#!/bin/bash
# Tests for send-heartbeat.sh and check-heartbeat.py with a fake gh
# that keeps issues in a JSON file. No network.
# shellcheck disable=SC2016,SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); HP=; trap '[ -n "$HP" ] && kill $HP 2>/dev/null; rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import json, os, re, sys
db = os.environ["DB"]; st = json.load(open(db))
open(os.environ["CALLS"], "a").write(" ".join(sys.argv[1:]).replace("\n", "\\n") + "\n")
if sys.argv[1] == "workflow": sys.exit(0)  # workflow enable: logged above
if "/actions/workflows/" in sys.argv[2]:
    wf = os.environ.get("WFSTATE", "")
    if wf == "ERR": sys.exit(1)
    print(wf); sys.exit(0)
a = sys.argv[2:]; path = None; meth = "GET"; f = {}; labels = []
i = 0
while i < len(a):
    if a[i] == "-X": meth = a[i+1]; i += 2
    elif a[i] == "-f":
        k, v = a[i+1].split("=", 1)
        if k == "labels[]": labels.append(v)
        else: f[k] = v
        i += 2
    else: path = path or a[i]; i += 1
out = None
m = re.match(r"repos/[^/]+/[^/]+/issues(?:/(\d+))?(/comments)?(?:\?labels=(\w[\w-]*)&state=open.*)?$", path)
n, com, lab = m.group(1), m.group(2), m.group(3)
if lab: out = [x for x in st["issues"] if lab in x["labels"] and x["state"] == "open"]
elif com: st["comments"].append([int(n), f["body"]]); out = {}
elif n and meth == "GET": out = [x for x in st["issues"] if x["number"] == int(n)][0]
elif n and meth == "PATCH":
    x = [x for x in st["issues"] if x["number"] == int(n)][0]; x.update(f); out = x
elif meth == "POST":
    x = {"number": len(st["issues"]) + 1, "state": "open", "labels": labels, **f}
    st["issues"].append(x); out = x
json.dump(st, open(db, "w"))
print(json.dumps(out))
G
chmod +x "$T/gh"
export GH=$T/gh DB=$T/db CALLS=$T/calls REPO=o/r HEARTBEAT_REPO=o/r HEARTBEAT_ISSUE=1
# fake secretary (never the real queue); status line from $T/secst
export SECRETARY_CMD=$T/sec; echo "waiting 0, given 0, outbox 0, failing no, oldest 0 min" > "$T/secst"
printf '#!/bin/sh\n[ -f %s/secst ] || exit 1\ncat %s/secst\n' "$T" "$T" > "$T/sec"; chmod +x "$T/sec"
# fake claude: auth status prints $T/auth (rc 1 when logged out, like the real one)
export CLAUDE_BIN=$T/claude
printf '#!/bin/sh\ncat %s/auth\ngrep -q "true" %s/auth\n' "$T" "$T" > "$T/claude"; chmod +x "$T/claude"
echo '{"loggedIn": true, "loginExpiresAt": "2099-01-01T00:00:00.000Z", "email": "a@example.com"}' > "$T/auth"
reset() { echo '{"issues":[{"number":1,"state":"open","labels":["heartbeat"],"author_association":"OWNER","body":"x"}],"comments":[]}' > "$DB"; : > "$CALLS"; }
nalerts() { python3 -c 'import json,sys; print(sum(1 for x in json.load(open(sys.argv[1]))["issues"] if "server-down" in x["labels"] and x["state"]=="open"))' "$DB"; }
chk() { python3 -I "$D/check-heartbeat.py" 2>&1; }

reset; out=$(sh "$D/send-heartbeat.sh"); rc=$?
body=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][0]["body"])' "$DB")
check "1 send: one API call, body has epoch + utc + disk" '[ $rc -eq 0 ] && [ "$(wc -l < "$CALLS")" = 1 ] && grep -q "^last-seen-epoch: [0-9]\{10\}$" <<<"$body" && grep -q "^last-seen-utc: 20..-..-..T" <<<"$body" && grep -q "^disk-root-used: [0-9]*%$" <<<"$body"'
check "2 send: no hostname or username in body" '! grep -qiF "$(hostname)" <<<"$body" && ! sed "s/claude-login[a-z-]*//g" <<<"$body" | grep -qw "$(id -un)"'
out=$(HEARTBEAT_ISSUE="" sh "$D/send-heartbeat.sh" 2>&1); rc=$?
check "3 send: no issue number -> error" '[ $rc -ne 0 ]'

E0=$(sed -n 's/^last-seen-epoch: //p' <<<"$body")
out=$(NOW=$((E0+600)) chk); rc=$?
check "4 fresh: no alert" '[ $rc -eq 0 ] && [ "$(nalerts)" = 0 ] && [[ "$out" == *"ok: heartbeat 10 min old"* ]]'
out=$(NOW=$((E0+7200)) chk); rc=$?
check "5 stale: one alert opened" '[ $rc -eq 0 ] && [ "$(nalerts)" = 1 ] && [[ "$out" == *"opened alert"* ]]'
out=$(NOW=$((E0+9000)) chk); rc=$?
check "6 still stale: no second alert" '[ $rc -eq 0 ] && [ "$(nalerts)" = 1 ] && [[ "$out" == *"already open"* ]]'
out=$(NOW=$((E0+60)) chk); rc=$?
check "7 fresh again: alert commented and closed" '[ $rc -eq 0 ] && [ "$(nalerts)" = 0 ] && grep -q "comments -X POST" "$CALLS" && [[ "$out" == *"closed alert"* ]]'
lastcom() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["comments"][-1][1])' "$DB"; }
check "7b recovery comment carries [L4 heartbeat] (#434)" '[[ "$(lastcom)" == "[L4 heartbeat] Heartbeat is back ("* ]]'
out=$(NOW=$((E0+3700)) MAX_AGE_MIN=120 chk)
check "8 MAX_AGE_MIN respected (61 min < 120: ok)" '[ "$(nalerts)" = 0 ] && [[ "$out" == *"ok:"* ]]'
echo '{"issues":[],"comments":[]}' > "$DB"; out=$(chk); rc=$?
check "9 no heartbeat issue: run fails" '[ $rc -ne 0 ] && [[ "$out" == *"no open issue"* ]]'
reset; out=$(chk); rc=$?
check "10 no time in issue: run fails" '[ $rc -ne 0 ] && [[ "$out" == *"no last-seen-epoch"* ]]'
# alert notifies the user: @mention + assignee (login only from env)
echo '{"issues":[{"number":1,"state":"open","labels":["heartbeat"],"author_association":"OWNER","body":"last-seen-epoch: 100"}],"comments":[]}' > "$DB"
NOW=99999 NOTIFY_LOGIN=someone chk >/dev/null
al=$(python3 -c 'import json,sys; x=[i for i in json.load(open(sys.argv[1]))["issues"] if "server-down" in i["labels"]][0]; print(x["body"], "|", x.get("assignees[]",""))' "$DB")
check "11 alert @mentions and assigns NOTIFY_LOGIN" '[[ "$al" == *"cc @someone"*"| someone" ]]'
echo '{"issues":[{"number":1,"state":"open","labels":["heartbeat"],"author_association":"OWNER","body":"last-seen-epoch: 100"}],"comments":[]}' > "$DB"
NOW=99999 chk >/dev/null
al=$(python3 -c 'import json,sys; x=[i for i in json.load(open(sys.argv[1]))["issues"] if "server-down" in i["labels"]][0]; print(x["body"], "|", x.get("assignees[]",""))' "$DB")
check "12 no NOTIFY_LOGIN: no mention, no assignee" '[[ "$al" != *"@"* ]] && [[ "$al" == *"| " ]]'
# secretary watchdog: the heartbeat carries the last good collect
export STATE_DIR=$T/st; mkdir -p "$STATE_DIR"; echo 1700000000 > "$STATE_DIR/secretary-last-ok"
reset; sh "$D/send-heartbeat.sh" >/dev/null
b2=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][0]["body"])' "$DB")
check "13 send: body has queue-last-ok-epoch" 'grep -qx "queue-last-ok-epoch: 1700000000" <<<"$b2"'
E1=$(sed -n 's/^last-seen-epoch: //p' <<<"$b2")
sdown() { python3 -c 'import json,sys; print(sum(1 for x in json.load(open(sys.argv[1]))["issues"] if "secretary-down" in x["labels"] and x["state"]=="open"))' "$DB"; }
out=$(NOW=$((E1+60)) chk)
check "14 server alive, queue stale: one secretary-down alert" '[ "$(sdown)" = 1 ] && [[ "$out" == *"secretary-down: opened"* ]] && [ "$(nalerts)" = 0 ]'
out=$(NOW=$((E1+120)) chk)
check "15 still stale: no second alert" '[ "$(sdown)" = 1 ]'
echo "$E1" > "$STATE_DIR/secretary-last-ok"; sh "$D/send-heartbeat.sh" >/dev/null
out=$(NOW=$((E1+60)) chk)
check "16 queue fresh again: alert closed" '[ "$(sdown)" = 0 ] && [[ "$out" == *"secretary-down: closed"* ]]'
rm -f "$STATE_DIR/secretary-last-ok"; reset; sh "$D/send-heartbeat.sh" >/dev/null
out=$(NOW=$((E1+60)) chk)
check "17 no secretary on this server (none): no alert" '[ "$(sdown)" = 0 ]'
# claude-stuck: oldest unclosed item older than 120 min while the server is alive
stuck() { python3 -c 'import json,sys; print(sum(1 for x in json.load(open(sys.argv[1]))["issues"] if "claude-stuck" in x["labels"] and x["state"]=="open"))' "$DB"; }
echo "waiting 2, given 1, outbox 0, failing no, oldest 150 min" > "$T/secst"
reset; sh "$D/send-heartbeat.sh" >/dev/null
b3=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][0]["body"])' "$DB")
E2=$(sed -n 's/^last-seen-epoch: //p' <<<"$b3")
check "18 send: body has queue-oldest-min from the secretary" 'grep -qx "queue-oldest-min: 150" <<<"$b3"'
out=$(NOW=$((E2+60)) chk)
check "19 oldest 150 > 120 min: one claude-stuck alert" '[ "$(stuck)" = 1 ] && [[ "$out" == *"claude-stuck: opened"* ]]'
echo "waiting 0, given 0, outbox 0, failing no, oldest 0 min" > "$T/secst"; sh "$D/send-heartbeat.sh" >/dev/null
out=$(NOW=$((E2+60)) chk)
check "20 answered again: claude-stuck closed" '[ "$(stuck)" = 0 ] && [[ "$out" == *"claude-stuck: closed"* ]]'
rm -f "$T/secst"; reset; sh "$D/send-heartbeat.sh" >/dev/null
b4=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][0]["body"])' "$DB")
out=$(NOW=$((E2+60)) chk)
check "21 no secretary: queue-oldest-min none, no alert" 'grep -qx "queue-oldest-min: none" <<<"$b4" && [ "$(stuck)" = 0 ]'
# Public repo: a stranger's fake heartbeat issue (fresh time) must not hide
# the owner's stale one. Labels need triage access (GitHub docs), this is
# the backstop: only the repo OWNER's heartbeat issue counts.
echo '{"issues":[{"number":1,"state":"open","labels":["heartbeat"],"author_association":"NONE","body":"last-seen-epoch: 99990"},{"number":2,"state":"open","labels":["heartbeat"],"author_association":"OWNER","body":"last-seen-epoch: 100"}],"comments":[]}' > "$DB"
out=$(NOW=99999 chk); rc=$?
check "22 stranger's fresh fake ignored: owner's stale heartbeat alerts" '[ $rc -eq 0 ] && [ "$(nalerts)" = 1 ]'
echo '{"issues":[{"number":1,"state":"open","labels":["heartbeat"],"author_association":"NONE","body":"last-seen-epoch: 99990"}],"comments":[]}' > "$DB"
out=$(NOW=99999 chk); rc=$?
check "23 only a stranger's heartbeat issue: run fails (none from the owner)" '[ $rc -ne 0 ] && [[ "$out" == *"no open issue"* ]]'
# 60-day rule (GitHub docs, disabling-and-enabling-a-workflow): public
# repos turn off scheduled workflows after 60 days without activity.
# While alive, the sender turns its watcher back on.
reset; out=$(HEARTBEAT_WORKFLOW=check-heartbeat.yml WFSTATE=active sh "$D/send-heartbeat.sh"); rc=$?
check "24 watcher active: heartbeat sent, nothing enabled" '[ $rc -eq 0 ] && ! grep -q "^workflow enable" "$CALLS" && grep -q "PATCH" "$CALLS"'
reset; out=$(HEARTBEAT_WORKFLOW=check-heartbeat.yml WFSTATE=disabled_inactivity sh "$D/send-heartbeat.sh"); rc=$?
check "25 watcher disabled for inactivity: re-enabled, said" '[ $rc -eq 0 ] && grep -qx "workflow enable check-heartbeat.yml -R o/r" "$CALLS" && [[ "$out" == *"re-enabled"* ]]'
reset; out=$(HEARTBEAT_WORKFLOW=check-heartbeat.yml WFSTATE=disabled_manually sh "$D/send-heartbeat.sh" 2>&1); rc=$?
check "26 disabled by hand: left alone (the user chose it), noted" '[ $rc -eq 0 ] && ! grep -q "^workflow enable" "$CALLS" && [[ "$out" == *"disabled_manually"* ]]'
reset; out=$(HEARTBEAT_WORKFLOW=check-heartbeat.yml WFSTATE=ERR sh "$D/send-heartbeat.sh" 2>&1); rc=$?
check "27 state lookup fails: heartbeat still sent" '[ $rc -eq 0 ] && grep -q "PATCH" "$CALLS"'
# claude-login (#99): logged out or expiring soon -> one alert
lgn() { python3 -c 'import json,sys; print(sum(1 for x in json.load(open(sys.argv[1]))["issues"] if "claude-login" in x["labels"] and x["state"]=="open"))' "$DB"; }
bod() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][0]["body"])' "$DB"; }
echo "waiting 0, given 0, outbox 0, failing no, oldest 0 min" > "$T/secst"
reset; sh "$D/send-heartbeat.sh" >/dev/null; b5=$(bod); E3=$(sed -n 's/^last-seen-epoch: //p' <<<"$b5")
out=$(NOW=$((E3+60)) chk)
check "28 logged in, far expiry: fields sent, no alert, no email" 'grep -qx "claude-login: yes" <<<"$b5" && grep -qx "claude-login-expires-epoch: 4070908800" <<<"$b5" && ! grep -q "example.com" <<<"$b5" && [ "$(lgn)" = 0 ]'
echo '{"loggedIn": false, "loginExpiresAt": null}' > "$T/auth"; sh "$D/send-heartbeat.sh" >/dev/null; b6=$(bod)
out=$(NOW=$((E3+60)) chk)
check "29 logged out: one claude-login alert" 'grep -qx "claude-login: no" <<<"$b6" && grep -qx "claude-login-expires-epoch: none" <<<"$b6" && [ "$(lgn)" = 1 ] && [[ "$out" == *"claude-login: opened"* ]]'
out=$(NOW=$((E3+120)) chk)
check "30 still out: no second alert" '[ "$(lgn)" = 1 ]'
echo '{"loggedIn": true, "loginExpiresAt": "2099-01-01T00:00:00.000Z"}' > "$T/auth"; sh "$D/send-heartbeat.sh" >/dev/null
out=$(NOW=$((E3+60)) chk)
check "31 logged in again: alert closed" '[ "$(lgn)" = 0 ] && [[ "$out" == *"claude-login: closed"* ]]'
out=$(NOW=$((4070908800-86400)) MAX_AGE_MIN=99999999 chk)
check "32 expires in 1 day (< 3): alert says 24 h left" '[ "$(lgn)" = 1 ] && grep -q "(24 h left)" "$CALLS"'
reset; CLAUDE_BIN=$T/nope sh "$D/send-heartbeat.sh" >/dev/null; b7=$(bod)
out=$(NOW=$((E3+60)) chk)
check "33 no claude binary: unknown, no alert" 'grep -qx "claude-login: unknown" <<<"$b7" && [ "$(lgn)" = 0 ]'
# Manager session alarm on the server (#304): fake clock (NOW), fake gh,
# a real flock on a temp lock stands in for the manager Claude.
export CLAUDE_LOCK=$T/claude.lock; MS=$T/ms; export BOOT_TIME=0
export CLAUDE_UID=99999  # a real claude of mine must not count (#3922)
mgr() { STATE_DIR=$MS python3 -I "$D/check-manager-session.py" 2>&1; }
# hold: the sleep itself keeps fd 9 (the lock); no output pipe kept open.
hold() { ( exec 9>"$CLAUDE_LOCK"; flock 9; exec sleep 600 ) >/dev/null 2>&1 & HP=$!; sleep 0.3; }
mstuck() { python3 -c 'import json,sys; print(sum(1 for x in json.load(open(sys.argv[1]))["issues"] if "claude-stuck" in x["labels"] and x["state"]=="open"))' "$DB"; }
posts() { grep -c "issues -X POST" "$CALLS"; }
reset; rm -rf "$MS"; T0=1000000
out=$(NOW=$T0 mgr)
check "34 manager gone: tick 0 starts the clock, no alert" '[ "$(mstuck)" = 0 ] && [ "$(cat $MS/manager-down-since)" = $T0 ]'
out=$(NOW=$((T0+600)) mgr)
check "35 down 10 min: no alert" '[ "$(mstuck)" = 0 ] && [[ "$out" == *"down 10 min"*waiting* ]]'
out=$(NOW=$((T0+960)) mgr)
check "36 down 16 min: exactly one claude-stuck alert, no cc" '[ "$(mstuck)" = 1 ] && [ "$(posts)" = 1 ] && [[ "$out" == *"opened alert #2"* ]] && ! grep -q "cc @o" "$CALLS" && grep -q "assignees\[\]=o" "$CALLS"'
out=$(NOW=$((T0+1800)) mgr)
check "37 down 30 min: still one alert, nothing new posted" '[ "$(mstuck)" = 1 ] && [ "$(posts)" = 1 ]'
# The GitHub check closes its own claude-stuck when the queue is fine,
# but must leave this one open (only the server knows the session).
E4=$(date +%s); echo "{\"issues\":$(python3 -c 'import json,sys; print(json.dumps(json.load(open(sys.argv[1]))["issues"]))' "$DB" | sed "s/\"body\": \"x\"/\"body\": \"last-seen-epoch: $E4\\\\nqueue-oldest-min: 5\"/"),\"comments\":[]}" > "$DB"
out=$(NOW=$((E4+60)) chk)
check "38 GitHub check, queue fine: leaves the manager alarm open" '[ "$(mstuck)" = 1 ] && [[ "$out" != *"claude-stuck: closed"* ]]'
hold; out=$(NOW=$((T0+2400)) mgr)
check "39 session back (lock held): alert closed, state cleared" '[ "$(mstuck)" = 0 ] && [[ "$out" == *"closed alert #2"* ]] && [ ! -e $MS/manager-down-alert ] && [ ! -e $MS/manager-down-since ]'
check "39b manager-session close comment carries [L4 heartbeat] (#434)" '[[ "$(lastcom)" == "[L4 heartbeat] "*" Closing." ]]'
nc=$(wc -l < "$CALLS"); out=$(NOW=$((T0+2700)) mgr); kill $HP 2>/dev/null; wait $HP 2>/dev/null
check "40 still live: no gh call at all" '[[ "$out" == "ok: manager session live" ]] && [ "$(wc -l < "$CALLS")" = "$nc" ]'
reset; rm -rf "$MS"; mkdir -p "$MS"; touch "$MS/STOP-ALL"
NOW=$T0 mgr >/dev/null; out=$(NOW=$((T0+3600)) mgr)
check "41 STOP-ALL (on purpose): no clock, no alert" '[ "$(mstuck)" = 0 ] && [ ! -e $MS/manager-down-since ] && [[ "$out" == *STOP-ALL* ]]'
rm -f "$MS/STOP-ALL"; echo $((T0-100)) > "$MS/manager-down-since"
out=$(BOOT_TIME=$T0 NOW=$((T0+300)) mgr)
check "42 down-since before the last boot: counts from boot, no alert" '[ "$(mstuck)" = 0 ] && [ "$(cat $MS/manager-down-since)" = $((T0+300)) ]'
# health-down (#521): runner's last run older than 10 min while alive
hdown() { python3 -c 'import json,sys; print(sum(1 for x in json.load(open(sys.argv[1]))["issues"] if "health-down" in x["labels"] and x["state"]=="open"))' "$DB"; }
hbeat() { printf "%s\n" "{\"issues\":[{\"number\":1,\"state\":\"open\",\"labels\":[\"heartbeat\"],\"author_association\":\"OWNER\",\"body\":\"last-seen-epoch: 10000\\n$1\"}],\"comments\":[]}" > "$DB"; }
SD=$T/hstate; mkdir -p "$SD"; echo 9500 > "$SD/health-last-run"
reset; STATE_DIR=$SD sh "$D/send-heartbeat.sh" >/dev/null
b6=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][0]["body"])' "$DB")
check "43 send: body has health-last-run from the state dir" 'grep -qx "health-last-run: 9500" <<<"$b6"'
hbeat "health-last-run: 9700"; out=$(NOW=10060 chk)
check "44 health 6 min old: ok, no alert" '[ "$(hdown)" = 0 ] && [[ "$out" == *"ok:"* ]]'
hbeat "health-last-run: 9340"; out=$(NOW=10000 chk)
check "45 health 11 min old: one health-down alert" '[ "$(hdown)" = 1 ] && [[ "$out" == *"health-down: opened"* ]]'
out=$(NOW=10060 chk)
check "46 second run: no duplicate alert" '[ "$(hdown)" = 1 ] && [[ "$out" != *"health-down: opened"* ]]'
python3 - "$DB" <<'PY'
import json, sys
st = json.load(open(sys.argv[1])); st["issues"][0]["body"] = st["issues"][0]["body"].replace("9340", "10050")
json.dump(st, open(sys.argv[1], "w"))
PY
out=$(NOW=10060 chk)
check "47 runner back: alert closed" '[ "$(hdown)" = 0 ] && [[ "$out" == *"health-down: closed"* ]]'
hbeat "queue-oldest-min: 1"; out=$(NOW=10060 chk)
check "48 field missing (old sender): no alert" '[ "$(hdown)" = 0 ]'
hbeat "health-last-run: none"; out=$(NOW=10060 chk)
check "49 field none (runner not installed): no alert" '[ "$(hdown)" = 0 ]'
# Manager-down digest (#1136, plan manager-duties.md card F): pure rules
# first, then the hourly body edit through the fake gh.
dg() { python3 -I - "$D/check-manager-session.py" "$@" <<'PY'
import importlib.machinery, importlib.util, json, sys, os
os.environ.setdefault("HEARTBEAT_REPO", "o/r")
ld = importlib.machinery.SourceFileLoader("cms", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("cms", ld)); ld.exec_module(m)
print(eval(sys.argv[2]))
PY
}
ITEMS='[("PR 5: auto-review refused", 100), ("PR 6: OK is a comment", 50), ("PR 7: approved but protected", 70), ("user comment", 10), ("another", 30)]'
out=$(dg "m.counts($ITEMS, [], {})")
check "50 duty 1/2/3 split: refused (2, oldest 50), protected (1), rest (2, oldest 10), no double count" '[[ "$out" == "{1: (2, 50), 2: (1, 70), 3: (2, 10), 5: (0, None), 12: (0, None)}" ]]'
CARDS='[{"number":1,"state":"OPEN","status":"In progress","labels":["manager"],"updated":"2026-01-01T00:00:00Z"},{"number":2,"state":"OPEN","status":"Queued","labels":["manager"],"updated":"2026-01-01T01:00:00Z"},{"number":3,"state":"OPEN","status":"Queued","labels":["worker-ok"],"updated":"2026-01-01T00:00:00Z"},{"number":4,"state":"CLOSED","status":"Queued","labels":["manager"]},{"number":5,"state":"OPEN","status":"Queued","labels":["manager"],"updated":"2026-01-01T02:00:00Z"}]'
FL='{1: {"kind": "flag", "t": 777}, 3: {"kind": "flag", "t": 5}, 4: {"kind": "flag", "t": 5}, 5: {"kind": "done", "t": 9}}'
out=$(dg "m.counts([], json.loads('$CARDS'), $FL)")
check "51 flagged = open, manager-labelled, kind not done (card 1 only); Queued+manager excludes flagged (cards 2, 5); worker-ok and closed cards ignored" '[[ "$out" == *"5: (1, 777)"* && "$out" == *"12: (2, 1767229200)"* ]]'
FL2='{1: {"kind": "retested", "t": 777}, 5: {"kind": "done", "t": 9}}'
out=$(dg "m.counts([], json.loads('$CARDS'), $FL2)")
check "51b #3886 a retested row is not an open flag (card 1 not counted)" '[[ "$out" == *"5: (0, None)"* ]]'
out=$(dg "m.digest(m.counts(None, None, {}), 0)")
check "52 unreadable sources say unknown for every duty, never 0" '[ "$(grep -c "unknown (source unreadable)" <<<"$out")" = 5 ]'
out=$(dg "m.digest({1: (2, 0), 3: (0, None), 2: (1, 0), 5: (0, None), 12: (0, None)}, 7500)")
check "53 digest: duty numbers in order, count and age (2 h 5 min), no age for 0" '[[ "$out" == *"- 1. PRs the gates refused"*": 2, oldest 125 min"* ]] || [[ "$out" == *": 2, oldest 2 h 5 min"* ]]'
out=$(TZ=America/Chicago dg 'm.epoch("2026-07-01T00:00:00Z")')
check "53b epoch is UTC in a DST zone (TZ=America/Chicago, July): 1782864000" '[ "$out" = 1782864000 ]'
# integration: a fresh outage with a secretary db, flags and a fake board
reset; rm -rf "$MS"; mkdir -p "$MS"; T1=2000000
python3 - "$MS/secretary.db" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, title TEXT, created TEXT, status TEXT DEFAULT 'waiting', due TEXT)")
c.executemany("INSERT INTO items(title, created) VALUES (?,?)", [("PR 9: auto-review refused", "2026-01-01T00:00:00Z"), ("hello", "2026-01-01T00:00:00Z")])
c.commit()
PY
printf '#!/bin/sh\necho '"'"'[{"number":8,"state":"OPEN","status":"Queued","labels":["manager"],"updated":"2026-01-01T00:00:00Z"}]'"'"'\n' > "$T/board"; chmod +x "$T/board"
export BOARD=$T/board
dbody() { python3 -c 'import json,sys; print([x for x in json.load(open(sys.argv[1]))["issues"] if "claude-stuck" in x["labels"]][0]["body"])' "$DB"; }
comments() { grep -c "/comments" "$CALLS"; }
NOW=$T1 mgr >/dev/null; NOW=$((T1+960)) mgr >/dev/null
check "54 opening body already carries the digest (1 refused, 1 secretary, 1 Queued manager card)" '[[ "$(dbody)" == *"- 1. PRs the gates refused"*": 1, oldest"* && "$(dbody)" == *"- 12. manager-labelled"*": 1"* ]]'
echo "marker-before-edit" > "$T/mark"; : > "$CALLS"
out=$(NOW=$((T1+960+1800)) mgr)
check "55 30 min after: no edit, no call" '[ ! -s "$CALLS" ] && [[ "$out" == *"already open"* ]]'
sqlite3 "$MS/secretary.db" "INSERT INTO items(title, created) VALUES ('x', '2026-01-01T00:00:00Z')" 2>/dev/null || python3 -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("INSERT INTO items(title, created) VALUES (?,?)", ("x","2026-01-01T00:00:00Z")); c.commit()' "$MS/secretary.db"
out=$(NOW=$((T1+960+3700)) mgr)
check "56 an hour after: body EDITED (PATCH, new count 2), no comment posted" '[[ "$out" == *"digest edited"* ]] && grep -q "issues/[0-9]* -X PATCH" "$CALLS" && [ "$(comments)" = 0 ] && [[ "$(dbody)" == *"- 3. secretary queue"*": 2, oldest"* ]]'
check "57 no cap: body has no ALERT-claude-work line" '[[ "$(dbody)" != *ALERT-claude-work* ]]'
touch "$MS/ALERT-claude-work"
out=$(NOW=$((T1+960+7400)) mgr)
check "58 cap hit later: first line says so, no mention" '[[ "$(dbody | sed -n 2p)" == "The watchdog stopped restarting"* ]] && [[ "$(dbody)" != *"cc @o"* ]]'
out=$(NOW=$((T1+960+11100)) mgr)
check "59 next hourly edit: still says so, no second mention" '[[ "$(dbody | sed -n 2p)" == "The watchdog stopped restarting"* ]] && [[ "$(dbody)" != *"cc @o"* ]]'
rm -f "$MS/secretary.db"; out=$(NOW=$((T1+960+14800)) mgr)
check "60 secretary db gone: edit still happens, duty 3 unknown" '[[ "$out" == *"digest edited"* ]] && [[ "$(dbody)" == *"3. secretary queue"*unknown* ]]'
hold; NOW=$((T1+20000)) mgr >/dev/null; kill $HP 2>/dev/null; wait $HP 2>/dev/null
check "61 session back: digest state cleared with the alert" '[ ! -e $MS/manager-down-digest ] && [ ! -e $MS/manager-down-cap-mentioned ]'
I=$D/install-heartbeat.sh
check "62 installer no longer enables the manager timer (#2619)" '! grep -q "enable.*check-manager-session" "$I" && [ ! -e "$D/check-manager-session.timer" ] && [ ! -e "$D/check-manager-session.service" ]'
check "63 installer disables the old timer" 'grep -q "disable --now check-manager-session.timer" "$I"'
check "64 retired-units.d lists it" 'grep -q "^check-manager-session " "$D/../../claude/continuous-work/retired-units.d/check-manager-session"'
unset BOARD
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
