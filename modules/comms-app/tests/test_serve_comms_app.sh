#!/bin/bash
# Tests serve-comms-app.py on 127.0.0.1 with a fake gh. No network.
# shellcheck disable=SC2016,SC2034,SC2086  # SC2086: $U holds only a URL with a numeric port (checked below)
S=$(cd "$(dirname "$0")/.." && pwd)/serve-comms-app.py
T=$(mktemp -d); PID=""
trap 'kill $PID 2>/dev/null; rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cp "$(dirname "$0")/fake-gh.py" "$T/gh"
chmod +x "$T/gh"; mkdir -p "$T/st"
printf '#1 [Next] old next\n#2 [Waiting on user] needs you\n#4 [Next] P0 next\n' > "$T/st/board-snapshot.txt"
mkdir -p "$T/wiki/sub" "$T/outside"; echo "<p>wiki home</p>" > "$T/wiki/index.html"; echo "<p>deep</p>" > "$T/wiki/sub/index.html"
echo secret > "$T/outside/s.html"; ln -s "$T/outside/s.html" "$T/wiki/link.html"; echo x > "$T/wiki/a.sh"
export WIKI_HTML=$T/wiki
# fake board (#96): Inbox card + 25 Done cards; only the last 20 Done kept
printf '#!/bin/sh\necho "$*" >> "$BOARD_LOG"\necho "#83 [Inbox] firewall"\necho "#2 [Verify] stale"\nfor i in $(seq 1 25); do echo "#$((i+100)) [Done] d$i"; done\n' > "$T/board"
chmod +x "$T/board"; export BOARD=$T/board BOARD_LOG=$T/board.log
printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "$SEC_ARGS"\necho "chat queued: item 5"\n' > "$T/sec"; chmod +x "$T/sec"
cat > "$T/claude" <<'C'
#!/usr/bin/env python3
import json, os, sys, time
open(os.environ["CL_ARGS"], "w").write(json.dumps({"argv": sys.argv[1:], "cwd": os.getcwd()}))
open(os.environ.get("CL_RUNS", "/dev/null"), "a").write("x\n")
q = sys.argv[sys.argv.index("-p") + 1]
if "SLOW" in q: time.sleep(2)
if "FAIL" in q: print("API Error: 401 fake auth", file=sys.stderr); sys.exit(1)
res = "port 8080 (wiki/a.md)"
if q.startswith("<note>"): res = q[7:-8]  # #4287: relay rewrite echoes the note
if "UPDATE-CARD" in q: res = "sorry" if "BADSUM" in q else 'Here: {"line": "Asks you: a or b \u2713", "group": "needs-decision"}'
if "ROUTEBAD" in q: res = "noted\nROUTE: soon"
elif "ROUTENEW" in q: res = "I will pass this on.\nROUTE: new wants dark mode"
elif "ROUTE" in q: res = "I will pass this on.\nROUTE: #80 wants zoom"
print(json.dumps({"result": res, "session_id": "11111111-2222-3333-4444-555555555555",
                  "usage": {"input_tokens": 5, "output_tokens": 7, "cache_read_input_tokens": 100, "cache_creation_input_tokens": 10},
                  "total_cost_usd": 0.001}))
C
chmod +x "$T/claude"; mkdir -p "$T/wmd/decisions"; echo "# A" > "$T/wmd/a.md"; echo "# D" > "$T/wmd/decisions/0001-x.md"; echo bin > "$T/wmd/x.sh"
export CLAUDE_BIN=$T/claude CL_ARGS=$T/cl_args SCOPE_CMD='' RECEPTION_DIR=$T/rec WIKI_MD=$T/wmd
export SECRETARY=$T/sec SEC_ARGS=$T/sec_args SKETCH_REPO=p/q
cat > "$T/sched.py" <<'C'
import json, os
open(os.environ["SCHED_CALLS"], "a").write("x\n")
j = lambda n, p, s, f, r="success": dict(job=n, scope="user", period=p, secs=s, last=0, next=1797074880000000, result=r, failed=f, module="modules/m")
print(json.dumps({"jobs": [j("broke", "every 1min", 60, True, "exit-code"), dict(j("<b>x", "daily 07:00", 86400, False), why="Back up <cfg>"), dict(j("run-health-checks", "every 1min", 60, False), checks=[dict(name="<d>", every="15m", slot=10, at=":10")], checks_error="bad <x>")], "missing": ["ghost.timer"]}))
C
export SCHED_CMD=$T/sched.py SCHED_CALLS=$T/sched_calls
# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$(dirname "$0")/lib/free_port.sh"
TP=${TEST_PORT:-$(free_port)}  # #271: OS picks; TEST_PORT overrides
case $TP in ""|*[!0-9]*) echo "TEST_PORT must be a number" >&2; exit 2;; esac
export OPEN_FULL_S=0 GH_NEW=$T/gh_new GH_MANY=$T/gh_many COMMS_LIVE_DIR=$T/live COMMS_INPUT_CMD=$T/fake-input GH_CALLS=$T/calls GH=$T/gh STATE_DIR=$T/st COMMS_REPO=o/r ALERTS_ISSUES=o/alerts#1,o/alerts#2 APPROVE_REPOS=o/d,bad,o/x APPROVALS_TTL=600 BIND=127.0.0.1 PORT=$TP POSTED=$T/posted COMMS_PEOPLE='127.0.0.1=user1' WG_PEOPLE_FILE=$T/no-wg-people CLAUDE_STATUS_DIRS=$T/st2:$T/nodir GSU_LOG_DIR=$T/gsu PROC_DIR=$T/proc
export PREFETCH_ISSUES=0  # #966: background issue reads would change the read counts (SR7, LV3)
export PAIN_REPORT_JSON=$T/report.json  # #3239
export WORKER_ALARM_ENV=$T/claude-wake.env WORKER_ALARM_TTL=0  # #504
# #1149: worker-alarm must not read live state (its STATE ignores STATE_DIR)
export XDG_STATE_HOME=$T/xdg ROUTE_DB=$T/st/routes.db WORKER_STATUS_DIR=$T/wstatus ALARM_PRS_CMD="echo []" ALARM_STATE=$T/st/worker-alarm.json ALARM_LOG=$T/st/worker-alarm.log
export PAIN_CMD=true  # #3813: worker-alarm show raises pain for the planted old PR; fake it (#1999)
# #1185: plant, BEFORE the server starts, a fake gh (one old PR) on
# PATH and a stale status file where the tool reads it; the WA tests
# then prove the isolation above (part4.sh)
mkdir -p "$T/fakebin" "$WORKER_STATUS_DIR"
printf '#!/bin/sh\necho "[{\\"number\\":9,\\"createdAt\\":\\"2020-01-01T00:00:00Z\\",\\"headRefName\\":\\"claude2/9-x\\"}]"\n' > "$T/fakebin/gh"; chmod +x "$T/fakebin/gh"
printf '{"time": 1}' > "$WORKER_STATUS_DIR/claude2.json"
export PATH=$T/fakebin:$PATH
# #250: the Stop all tool is a fake that logs its argv
printf '#!/bin/sh\necho "$*" >> "$STOP_LOG"\n' > "$T/stopall"; chmod +x "$T/stopall"
export STOP_ALL_CMD=$T/stopall STOP_LOG=$T/stop.log
# #313: the wake unit start is a fake that logs its argv
printf '#!/bin/sh\necho "wake $*" >> "$WAKE_LOG"\n' > "$T/wake"; chmod +x "$T/wake"
export WAKE_CMD="$T/wake --no-block" WAKE_LOG=$T/wake.log CLAUDE_STATUS_NAME=claude
# #220: fake quarantined summarizer; logs each URL it was given
export LOOKUP_BIN=$T/lookup LOOKUP_DAILY_MAX=2 T_LK=$T/lk
cat > "$T/lookup" <<'L'
#!/bin/sh
echo "$1" >> "$T_LK"
echo 'raw screen: clean'
echo '<untrusted-data source="u" id="k" screen="clean">'
echo a; echo b; echo c
echo '- line one'
echo '</untrusted-data id="k">'
L
chmod +x "$T/lookup"
mkdir -p "$T/proc"; printf 'cpu 100 0 100 700 100 0 0 0\n' > "$T/proc/stat"; printf 'MemTotal: 1000 kB\nMemAvailable: 750 kB\n' > "$T/proc/meminfo"
python3 -I "$S" > "$T/log" 2>&1 & PID=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null http://127.0.0.1:$TP/ && break; sleep 0.3; done
U=http://127.0.0.1:$TP
out=$(curl -s $U/api/list)
check "1 list: red dots first by P (#108: P0 Next before plain Waiting), then the rest, no PRs" '[ "$(echo "$out" | python3 -c "import json,sys; print([i[\"n\"] for i in json.load(sys.stdin)])")" = "[4, 2, 1]" ]'
check "2 group: waiting card (no comment: column), Next card with an open question; not on an answered one" '[ "$(echo "$out" | python3 -c "import json,sys; print([i.get(\"grp\",\"\") for i in json.load(sys.stdin)])")" = "['"'"'Needs decision'"'"', '"'"'Needs decision'"'"', '"'"''"'"']" ]'
check "2b #127: lc = id of Claude's newest comment per issue" '[ "$(echo "$out" | python3 -c "import json,sys; print([i.get(\"lc\",0) for i in json.load(sys.stdin)])")" = "[504, 503, 502]" ]'
check "PL1 rows carry the priority; drawn after the dot, before the title (#134)" '[ "$(echo "$out" | python3 -c "import json,sys; print([i[\"p\"] for i in json.load(sys.stdin)])")" = "[0, 3, 3]" ] && [[ "$(curl -s $U/app.js)" == *"\"nodot\"));li.appendChild(el(\"span\",\"pr\",\"P\"+i.p));if(i.new)"* ]]'
page=$(curl -s $U/)
check "G1 list rows carry their board status; Next reads as Queued (#87, #141)" '[ "$(echo "$out" | python3 -c "import json,sys; print(\",\".join(i[\"status\"] for i in json.load(sys.stdin)))")" = "Queued,Waiting on user,Queued" ]'
# #219: Now = fresh task lines, not the board column
o0=$out; SD=$T/st/status; mkdir -p "$SD"; now=$(date +%s)
cp "$T/st/board-snapshot.txt" "$T/snap.bak"
echo "#1 [Now] old next" >> "$T/st/board-snapshot.txt"
printf '{"name":"cx","time":%s,"text":"x"}' "$now" > "$SD/cx.json"
printf '{"time":%s,"task":"#4 #8 fixing"}' "$now" > "$SD/cx.task"
sts() { curl -s $U/api/list | python3 -c "import json,sys; print(\",\".join(str(i[\"n\"])+i[\"status\"] for i in json.load(sys.stdin)))"; }
out=$(sts)
check "NO1 list: task line #4 -> Now; board-only Now #1 -> Queued (#219)" '[ "$out" = "4Now,2Waiting on user,1Queued" ]'
out=$(curl -s $U/api/issue/8?show=7 | python3 -c "import json,sys; print(json.load(sys.stdin)[\"status\"])")
check "NO2 issue detail: same rule, second #8 is not Now, board Queued (#395)" '[ "$out" = "Queued" ]'
out=$(curl -s $U/api/list | python3 -c "import json,sys; print(\",\".join(str(i[\"n\"])+\":\"+i.get(\"w\",\"\") for i in json.load(sys.stdin)))")
check "WC1 Now card carries its worker (task line owner), others none (#265)" '[ "$out" = "4:cx,2:,1:" ]'
# #4540: issue detail carries the block of the worker holding the card
# (#1 is Now on the raw board; #4 is not, its worker would be idle)
printf '{"name":"cw","time":%s,"text":"editing the file"}' "$now" > "$SD/cw.json"
printf '{"time":%s,"task":"#1 writing"}' "$now" > "$SD/cw.task"
blk() { curl -s $U/api/issue/$1 | python3 -c "import json,sys; b=json.load(sys.stdin).get(\"block\"); print(b and (b[\"name\"]+\"|\"+b[\"task\"]+\"|\"+b[\"step\"]))"; }
b2=$(blk 1); b8=$(blk 2); b2s=$(curl -s $U/api/status | python3 -c "import json,sys; print([b[\"name\"]+\"|\"+b[\"task\"]+\"|\"+b[\"step\"] for b in json.load(sys.stdin)[\"blocks\"] if b[\"name\"]==\"cw\"][0])")
out="$b2 / $b8 / $b2s"
rm -f "$SD/cw.json" "$SD/cw.task"
check "IB1 issue detail: held card -> the worker's block, same as /api/status; free card -> none (#4540)" '[ "$b2" = "cw|#1 writing|editing the file" ] && [ "$b2" = "$b2s" ] && [ "$b8" = None ]'
check "IB2 issue detail draws the block with the main page builder cblock, no second renderer (#4540)" 'J=$(curl -s $U/app.js); [[ "$J" == *"function cblock(b,d,T){"* && "$J" == *"S.appendChild(cblock(b,d,T))"* && "$J" == *"MW.appendChild(cblock(d.block,{},0))"* ]]'
# #463: the manager's task line names the worker's card too; the
# manager's file is read first, the card must still be the worker's
printf '{"name":"claude","time":%s,"text":"x"}' "$now" > "$SD/claude.json"
printf '{"time":%s,"task":"#4 reading your comment"}' "$now" > "$SD/claude.task"
out=$(curl -s $U/api/list | python3 -c "import json,sys; print(\",\".join(str(i[\"n\"])+\":\"+i.get(\"w\",\"\") for i in json.load(sys.stdin)))")
check "WC1b manager and worker on one card -> worker color (#463)" '[ "$out" = "4:cx,2:,1:" ]'
printf '{"time":%s,"task":"#2 reading"}' "$now" > "$SD/claude.task"
out=$(curl -s $U/api/list | python3 -c "import json,sys; print(\",\".join(str(i[\"n\"])+\":\"+i.get(\"w\",\"\") for i in json.load(sys.stdin)))")
check "WC1c manager alone on a card -> manager color (#463)" '[ "$out" = "4:cx,2:claude,1:" ]'
rm -f "$SD/claude.json" "$SD/claude.task"
printf '{"name":"cx","time":%s,"text":"x"}' $((now-901)) > "$SD/cx.json"
out=$(sts)
check "NO3 stale task line (901 s) -> no Now (#219)" '[ "$out" = "4Queued,2Waiting on user,1Queued" ]'
rm -r "$SD"; cp "$T/snap.bak" "$T/st/board-snapshot.txt"
out=$(NOW_RULE=$T/none.py STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
print(m.now_override({1: 'Now', 2: 'Queued'}))" "$S" 2>&1)
check "NO4 rule unreadable -> board as is (#219)" '[ "$out" = "{1: '"'"'Now'"'"', 2: '"'"'Queued'"'"'}" ]'
# #582 (0069): card group + ask kind + feed group, unit level
out=$(python3 -I -c "
import importlib.util as u, sys; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
A='[claude] Run gsu?\n<!-- ask-kind: approval -->\n<!-- ask: gsu done|hold -->'
D='[claude] Which?\n<!-- ask: a|b -->'
G=m.card_group
assert G('Pending approval','')==m.NEEDS_APPROVAL
assert G('Queued','approval')==m.NEEDS_APPROVAL
assert G('Queued','decision')==G('Queued',True)==G('Waiting on user','')==m.NEEDS_DECISION
assert G('Queued','')=='' and G('Now','')==''
assert G('Waiting on user','approval')==m.NEEDS_APPROVAL
assert m.shown_status('Pending approval','')=='Needs approval' and m.shown_status('Queued','')=='Queued'
K=m.ask_kind
assert K([A])=='approval' and K([D])=='decision' and K(['[claude] fyi'])==''
assert K(['yes',A])=='' , 'answered ask is closed'
# two asks in one comment, one approval marker: approval
assert K(['[claude] x\n<!-- ask-kind: approval -->\n<!-- ask: a|b -->\n<!-- ask: c|d -->'])=='approval'
# the newest open ask decides: a plain ask after an old approval one
assert K([D,'yes',A])=='decision'
# an approval word in options is not a marker
assert K(['[claude] Deploy now?\n<!-- ask: run|later -->'])=='decision'
F=m.feed_group
assert F(A)=='needs-approval' and F(D)=='needs-decision' and F('[claude] Verify it')=='ready-to-test'
assert list(m.FEED_GROUPS[:2])==['needs-approval','needs-decision']
print('unit ok')" "$S" 2>&1)
check "NG1 group, ask kind and feed group rules (#582)" '[ "$out" = "unit ok" ]'
out=$o0
check "F1 refresh button left of + reloads the list (#90)" 'P=$(curl -s $U/); [[ "$P" == *"<button id=\"refresh\" title=\"Refresh\"><svg width=\".75em\" height=\".75em\" viewBox=\"0 0 16 16\""* ]] && curl -s $U/app.js | grep -q "\$(\"refresh\").onclick=function(){load(1)}" && curl -s $U/app.css | grep -q "#new,#refresh,#gear,#chattab{font-size:var(--fs-2xl)"'
check "RF4 refresh: every on-screen row falls, no 5-row cap (#196), plus rows below until 10 cards (#133 v6)" 'J=$(curl -s $U/app.js); [[ "$J" == *"r.bottom>0&&(r.top<h||c<10)){L.push(e);if(e.tagName==\"LI\"&&!e.classList.contains(\"grp\"))c++"* && "$J" != *"c++<5"* ]]'
check "RF1 refresh: fresh list drops in, bottom first, off with reduce motion (#133)" 'J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); [[ "$J" == *"w=Math.round((n-1-i)*d)-g;"* && "$J" == *"animationDelay=w+\"ms\""* && "$J" == *"d=Math.min(60,600/n)"* && "$C" == *".drop{animation:drop .4s ease-in backwards}"* && "$C" == *"@media (prefers-reduced-motion:reduce){.drop,#sbar.drop{animation:none}}"* ]]'
check "RF2 pull-down reload = fresh drop; status lines, Now and pinned rows fall too (#133)" 'J=$(curl -s $U/app.js); [[ "$J" == *"load(nav&&nav.type==\"reload\"?1:0)"* && "$J" == *",A=[\$(\"usage\"),\$(\"sbar\"),\$(\"cstat\"),\$(\"ubar\")].concat(k(\"nowl\"),k(\"pins\"),k(\"list\"))"* ]]'
check "RF3 lighter fall; class dropped at end so search does not replay it (#133)" 'J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); [[ "$C" == *"87%{transform:translateY(-.25em)}"* && "$J" == *"document.addEventListener(\"animationend\",function(e){if(/^drop/.test(e.animationName))e.target.classList.remove(\"drop\")})"* ]]' 
check "RF5 refresh drops at once: before the fetch, from the saved list; fresh data redrawn only if changed, mid-fall (#133 v7)" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(c&&(!fresh||!\$(\"list\").children.length))show(JSON.parse(c));if(fresh)drop(t);"*"fetch(lq(fresh))"*"if(!fresh||j!=c)show(d);if(fresh)drop(t)})}"* && "$J" == *"g=Math.round(performance.now()-t)"* && "$J" == *"if(w<=-(L[i].id==\"sbar\"?550:400))continue;"* ]]'
check "RF6 search bar falls too, heavier bounce, still off with reduce motion (#133 v7)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#sbar.drop{animation:dropbig .55s ease-in backwards}"* && "$C" == *"74%{transform:translateY(-.9em)"* ]]'
check "SR1 no magnifier button: search bar always there (#86)" 'P=$(curl -s $U/); J=$(curl -s $U/app.js); [[ "$P" != *"id=\"search\""* && "$J" != *"\$(\"search\")"* && "$P" == *"<button id=\"new\" title=\"New issue\">+</button><button id=\"gear\""* ]]'
check "SR2 search box always shown, above the list (#86)" 'curl -s $U/ | grep -q "<div id=\"sbar\"><input id=\"sq\" type=\"search\"[^>]*><button id=\"sclr\"[^>]*>[^<]*</button></div><div id=\"cstat\"></div><div id=\"ubar\"><button id=\"recent\" [^>]*>.*</svg><span class=\"ulb\">Recent</span></button><button id=\"upd\" [^>]*>.*</button><button id=\"unread\" role=\"switch\" aria-checked=\"false\">Unread only</button></div><p id=\"unone\" hidden>Nothing unread</p><div id=\"recv\" hidden><ul id=\"recl\"></ul><p id=\"rend\"></p></div><div id=\"updv\" hidden><button id=\"gsubtn\" type=\"button\" hidden>Review gsu plan</button><button id=\"vfbtn\" type=\"button\" hidden>Review Verify cards</button><div id=\"updl\"></div><p id=\"uend\"></p></div><div id=\"utoast\" role=\"status\" hidden><span id=\"utxt\"></span><button id=\"uundo\" type=\"button\">Undo</button></div><section id=\"schedsec\" aria-label=\"Scheduled tasks\"><h2>Scheduled tasks</h2><ul id=\"schedl\"></ul><p id=\"schedf\" hidden></p><p id=\"schede\">No scheduled task has run yet</p></section><ul id=\"nowl\" hidden></ul><ul id=\"pins\" hidden></ul><ul id=\"list\">"'
check "SR3 search matches issue text too (body, first 120 chars, #925) (#86)" 'J=$(curl -s $U/app.js); [ "$(echo "$out" | python3 -c "import json,sys; d={i[\"n\"]:i for i in json.load(sys.stdin)}; print(d[4][\"b\"][:13], len(d[4][\"b\"]), d[1][\"b\"])")" = "Zebra details 120 " ] && [[ "$J" == *"li.dataset.b=i.b"* && "$J" == *"(li.textContent+\" \"+(li.dataset.b||\"\")).toLowerCase().indexOf(q)"* ]]'
check "SR4 typing filters by #n/title, hides empty groups; reload keeps filter" 'J=$(curl -s $U/app.js); [[ "$J" == *"\$(\"sq\").oninput=filter"* && "$J" == *"function filter(){"* && "$J" == *"toLowerCase().indexOf(q)"* && "$J" == *"row(i,L,nw)});NOWD=true;attach();filter();"* ]]'
n0=$(grep -c . "$T/calls"); curl -s -o /dev/null $U/api/list; n1=$(grep -c . "$T/calls")
check "SR6 list cached: a 2nd load within 20 s asks GitHub nothing (#86)" '[ "$n1" = "$n0" ]'
curl -s -o /dev/null $U/api/list?fresh=1; n2=$(grep -c . "$T/calls")
check "DM1 day/night switch only in settings, not the header (#163)" 'P=$(curl -s $U/); J=$(curl -s $U/app.js); [[ "$P" != *"id=\"mode\""* && "$P" == *"<div id=\"setmodal\" hidden>"*"<input type=\"checkbox\" id=\"darkmode\"> Dark mode</label>"* && "$J" == *"\$(\"darkmode\").checked=M!=\"light\";\$(\"darkmode\").onchange=function(){document.body.classList.toggle(\"dark\",this.checked);localStorage.setItem(\"mode\",this.checked?\"dark\":\"light\")}"* ]]'
d0=$(curl -s $U/api/list?done=1); n5=$(grep -c . "$T/calls"); curl -s -o /dev/null $U/api/list?done=1; n6=$(grep -c . "$T/calls")
check "SD1 done=1: closed issues last as Done, no PRs, not red; plain list has none (#161)" '[ "$(echo "$d0" | python3 -c "import json,sys; d=json.load(sys.stdin); print([i[\"n\"] for i in d], d[-1][\"status\"], bool(d[-1].get(\"grp\")), d[-1][\"b\"])")" = "[4, 2, 1, 9] Done False Walrus done" ] && [ "$(curl -s $U/api/list | python3 -c "import json,sys; print([i[\"n\"] for i in json.load(sys.stdin)])")" = "[4, 2, 1]" ]'
check "SD2 closed list cached too: 2nd done=1 load reads GitHub 0 times" '[ "$n6" = "$n5" ]'
check "SD3 settings: show done switch, off by default, saved; list URL asks done=1 (#161)" 'P=$(curl -s $U/); J=$(curl -s $U/app.js); [[ "$P" == *"<input type=\"checkbox\" id=\"showdone\"> Show done issues at the end"* && "$J" == *"var SHOWD=localStorage.getItem(\"done\")==\"1\",SDONE=localStorage.getItem(\"sdone\")!=\"0\",DONE=SHOWD||SDONE;"* && "$J" == *"if(DONE&&!w)load();else filter()"* && "$J" == *"if(DONE)a.push(\"done=1\")"* && "$J" == *"fetch(lq(fresh))"* && "$J" == *"fetch(lq()).then"* ]]'
check "SD4 search-done box, on by default; filter hides done rows unless searching (#161)" 'P=$(curl -s $U/); J=$(curl -s $U/app.js); [[ "$P" == *"<input type=\"checkbox\" id=\"searchdone\"> Search finds done issues"* && "$J" == *"if(i.status==\"Done\")li.dataset.d=\"1\""* && "$J" == *"var v=q?(!li.dataset.d||SDONE)&&"*":!li.dataset.pc&&(!li.dataset.d||SHOWD)"* ]]'
check "PN8 pinned card also in its list group, marked; pin block hides while searching (#145, #646)" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(pin)row(i,Pn,0);"* && "$J" == *"row(i,L,nw)});NOWD=true"* && "$J" != *"row(i,L,pin||nw)"* && "$J" == *"li.appendChild(el(\"small\",\"pinm\",\"pinned\"))"* && "$J" == *"i.pin&&i.status!=\"Done\"&&T_.id==\"list\"&&!pc"* && "$J" == *"if(pc)li.dataset.pc=\"1\""* && "$J" == *"\$(\"pins\").hidden=!!q||!\$(\"pins\").children.length"* ]]'
check "SR7 refresh (?fresh=1) skips the cache: 2 GitHub reads" '[ $((n2-n1)) = 2 ] && curl -s $U/app.js | grep -q "\$(\"refresh\").onclick=function(){load(1)}"'
# #398: a by-claude card asking in its body (no comment yet) needs you
touch "$GH_NEW"_bodyask; out=$(curl -s "$U/api/list?fresh=1"); rm -f "$GH_NEW"_bodyask; curl -s -o /dev/null "$U/api/list?fresh=1"
bd() { echo "$out" | python3 -c "import json,sys; print(sorted({i[\"n\"]: (i.get(\"grp\",\"\"), i.get(\"lc\",0)) for i in json.load(sys.stdin) if i[\"n\"] > 13}.items()))"; }
check "BA1 by-claude body ask: dot + issue id as lc; answered, older-than-window or no ask: none (#398)" '[ "$(bd)" = "[(14, ('"'"'Needs decision'"'"', 9014)), (15, ('"'"''"'"', 0)), (16, ('"'"''"'"', 0)), (17, ('"'"''"'"', 0))]" ]'
check "SR8 phone shows the last list at once, then updates (#86)" 'J=$(curl -s $U/app.js); [[ "$J" == *"var c=cl(),t=performance.now();if(c&&(!fresh||"*"show(JSON.parse(c));"* && "$J" == *"var j=JSON.stringify(d);"*"localStorage.setItem(\"list\",j);"* ]]'
check "SR5 x in gray circle clears search, shown only with text (#86)" 'P=$(curl -s $U/); C=$(curl -s $U/app.css); J=$(curl -s $U/app.js); [[ "$P" == *"<button id=\"sclr\" title=\"Clear search\" aria-label=\"Clear search\" hidden>"* && "$C" == *"#sclr{position:absolute;right:"*"border-radius:50%;background:var(--gray)"* && "$C" == *"#sq::-webkit-search-cancel-button{-webkit-appearance:none"* && "$J" == *"\$(\"sclr\").onclick=function(){\$(\"sq\").value=\"\";filter();\$(\"sq\").focus()}"* && "$J" == *"\$(\"sclr\").hidden=!\$(\"sq\").value"* ]]'
check "GS1 gear kept after + but hidden; the ? menu opens it (#88, #192)" 'P=$(curl -s $U/); [[ "$P" == *"+</button><button id=\"gear\" title=\"Settings\" hidden><svg"* ]] && curl -s $U/app.css | grep -q "#new,#refresh,#gear,#chattab{font-size:var(--fs-2xl)"'
check "PZ1 main page: pinch-zoom blocked again, swipes kept (#182)" 'C=$(curl -s $U/app.css); P=$(curl -s $U/); [[ "$C" == *"html,body{overflow-x:clip;max-width:100%;touch-action:pan-y}"* && "$C" != *"pinch-zoom"* && "$P" != *"maximum-scale"* ]]'
check "TS3 text boxes at least 16 px (#182)" 'C=$(curl -s $U/app.css); [[ "$C" == *"input,textarea,select{font-size:var(--fs-input)!important}"* ]]'
check "TS4 default follows phone text size, touch Safari only (#182)" 'C=$(curl -s $U/app.css); [[ "$C" == *"@supports (font:-apple-system-body){@media (hover:none){html{font:-apple-system-body}body{font-size:1em;"* ]]'
TK="$(dirname "$0")/check-app-css-tokens.py"; TA="$(dirname "$0")/app-css-raw-values-allowed.txt"
curl -s $U/app.css > "$T/app.css"
check "TK1 app.css: no raw value outside tokens and allow-list (#217)" 'out=$(python3 -I "$TK" "$TA" < "$T/app.css")'
check "AF1 approve bar floats at the top under the links, usage and search rows move down by --ah, max 30% tall (#844)" 'C=$(curl -s $U/app.css); J=$(curl -s $U/app.js); [[ "$C" == *"#approve:empty{display:none}body.list #approve{position:fixed;"*"top:calc(var(--hh,2.6em) + var(--lh,0px));z-index:6;"*"max-height:30vh;"*"overflow-y:auto"* && "$C" == *"body.list.hasap #usage{margin-top:var(--ah,0px)}"* && "$C" != *"hasap{padding"* && "$J" == *"A.appendChild(b)});apbar()"* ]]'
check "TK2 mutant: new raw hex color fails (#217)" '{ cat "$T/app.css"; echo "a{color:#123456}"; } | python3 -I "$TK" "$TA" | grep -q "raw value, use a token: hex:#123456"'
check "TK3 mutant: font size outside the list fails (#217)" '{ cat "$T/app.css"; echo "a{font-size:.95em}"; } | python3 -I "$TK" "$TA" | grep -q "font-size:.95em"'
check "TK4 mutant: radius outside the list fails (#217)" '{ cat "$T/app.css"; echo "a{border-radius:.45em}"; } | python3 -I "$TK" "$TA" | grep -q "border-radius:.45em"'
check "TK5 stale allow-list line fails; tokens and 1em/50% pass (#217)" 'printf "a{--x:#abcdef;color:var(--x);font-size:1em;border-radius:50%%}" | python3 -I "$TK" <(printf "hex:#123  # fixture\n") | grep -q "stale allow-list entry" && printf "a{--x:#abcdef;color:var(--x);font-size:1em;border-radius:50%%}" | python3 -I "$TK" /dev/null'
WC="$(dirname "$0")/check-worker-colors.py"
check "WC2 worker colors pass contrast, light and dark; names mapped; no input reads the real source (#265, #952)" 'python3 -I "$WC" && python3 -I "$WC" - < "$T/app.css"'
check "WC3 mutant: dark gold text background too light fails (#265)" 'sed "s/--w-gold:#3a3010/--w-gold:#8a4a4a/" "$T/app.css" | python3 -I "$WC" - | grep -q "dark gold: --muted on #8a4a4a"'
check "WC4 mutant: claude3 mapped to gold fails (#265)" 'sed "s/\[data-w=claude3\]{--wbg:var(--w-blue)/[data-w=claude3]{--wbg:var(--w-gold)/" "$T/app.css" | python3 -I "$WC" - | grep -q "map missing: \[data-w=claude3\]"'
check "WC7 mutant: claude6 mapped to gold fails (#940)" 'sed "s/\[data-w=claude6\]{--wbg:var(--w-teal)/[data-w=claude6]{--wbg:var(--w-gold)/" "$T/app.css" | python3 -I "$WC" - | grep -q "map missing: \[data-w=claude6\]"'
check "WC8 mutant: two colors the same fails (#940)" 'sed "s/--w-magenta:#f8e0f8/--w-magenta:#dff3f1/;s/--w-magenta-sh:#8e1a8e/--w-magenta-sh:#0f6b66/" "$T/app.css" | python3 -I "$WC" - | grep -q "light: magenta and teal share a color"'
check "WC10 mutant: a worker color near the Stop all red fails (#969)" 'sed "s/--w-gold-sh:#7a5c00/--w-gold-sh:#a85400/" "$T/app.css" | python3 -I "$WC" - | grep -q "within 40 degrees of hue of danger red"'
check "WC11 mutant: pink worker color near red fails (#969)" 'sed "s/--w-magenta-sh:#8e1a8e/--w-magenta-sh:#a8196b/" "$T/app.css" | python3 -I "$WC" - | grep -q "magenta: --w-magenta-sh"'
check "WC9 mutant: claude12 left unstyled fails (#940)" 'sed "s/\[data-w=claude12\]{/[data-w=claudeX]{/" "$T/app.css" | python3 -I "$WC" - | grep -q "map missing for claude12"'
check "WC5 one place: each worker hex once; colored rows and blocks get bg + offset shadow (#265, #216)" '(for h in fbf0c4 7a5c00 e1ebfc 1a56b0 dff3e2 22702b eee4fb 6a3aaf 3a3010 d9b43a 1c2a40 4a86e0 1b3322 45a552 2e2342 9467d8; do [ "$(grep -o "#$h" "$T/app.css" | wc -l)" = 1 ] || exit 1; done) && grep -qF "li[data-w],.cb[data-w]{background:var(--wbg,transparent);border:1px solid var(--wsh,transparent);box-shadow:3px 3px 0 var(--wsh,transparent)" "$T/app.css"'
check "WC6 rows and status blocks tagged with the worker; manager block titled Manager (#265)" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(i.w)li.dataset.w=i.w;"* && "$J" == *"nm=b.name==\"claude\"?\"Manager\":b.name;if(b.effort)nm+=\" \"+b.effort;c.dataset.w=b.name;"* ]]'
check "TS5 slider + follow-phone button in both settings (#182)" 'L="<label>Text size <input type=\"range\" id=\"textsize\" min=\"13\" max=\"27\" step=\"1\"></label><button id=\"tsreset\">"; [[ "$(curl -s $U/)" == *"$L"* && "$(curl -s $U/chat)" == *"$L"* ]]'
check "TS6 top.js: saved size applied, saved on slide, reset clears (#182)" 'J=$(curl -s $U/top.js); [[ "$J" == *"if(z)B.style.fontSize=z+\"px\""* && "$J" == *"localStorage.setItem(\"textsize\",this.value)"* && "$J" == *"localStorage.removeItem(\"textsize\");B.style.fontSize=\"\""* ]]'
check "NW1 Now list above pinned block (#186)" 'P=$(curl -s $U/); [[ "$P" == *"<ul id=\"nowl\" hidden></ul><ul id=\"pins\""* ]]'
check "NW2 Now rows go to nowl, hidden on search (#186)" 'J=$(curl -s $U/app.js); [[ "$J" == *"var nw=i.status==\"Now\";if(nw)"* && "$J" == *"row(i,L,nw)"* && "$J" == *"\$(\"nowl\").hidden=!!q||"* ]]'
check "SR10 status lines hide while the search has text, back when cleared (#376)" 'J=$(curl -s $U/app.js); [[ "$J" == *"var q=\$(\"sq\").value.trim()"* && "$J" == *"\$(\"cstat\").hidden=!!q;"* ]]'
check "GS2 settings sheet: conversation view switch, hidden at start" 'curl -s $U/ | grep -q "<div id=\"setmodal\" hidden>.*<input type=\"checkbox\" id=\"convview\">"'
check "GS3 setting saved on the phone, on by default (#112)" 'J=$(curl -s $U/app.js); [[ "$J" == *"localStorage.setItem(\"conv\""* && "$J" == *"var CONV=localStorage.getItem(\"conv\")!=\"0\""* && "$J" == *"document.body.classList.toggle(\"conv\",CONV)"* ]]'
check "GS4 conversation view: full screen under the title (#208), slides in from right, bubbles (user right)" 'C=$(curl -s $U/app.css); [[ "$C" == *"body.conv #box{inset:var(--hh,2.6em) 0 0 0;"*"animation:slidein"* && "$C" == *"@keyframes slidein{from{transform:translateX(100%)}"* && "$C" == *"body.conv .c{"*"margin-left:auto"* && "$C" == *"body.conv .c.claude{margin-left:0;margin-right:auto"* ]]'
check "CV1 conversation view: top close shows < (#88)" 'J=$(curl -s $U/app.js); [[ "$J" == *'"'"'$("close").textContent=CONV?"<":"x"'"'"'* && "$J" == *'"'"'setAttribute("aria-label",CONV?"Back":"Close")'"'"'* ]]'
check "CV2 back button: own full-width gray row under send (#88, #140)" 'P=$(curl -s $U/); C=$(curl -s $U/app.css); J=$(curl -s $U/app.js); [[ "$P" == *"<div id=\"frow\"><button id=\"pic\""*"<button id=\"send\">Send</button></div><button id=\"back\">&lt; Back</button><p id=\"msg\">"* && "$C" == *"#back{display:none"* && "$C" == *"body.conv #back{display:block;width:100%"*"border:1px solid var(--on-accent)"*"background:var(--gray);color:var(--on-accent)}"* && "$J" == *'"'"'$("back").onclick=function(){$("close").click()}'"'"'* ]]'
check "QN1 answer button sends Q k/n prefix (#113)" 'J=$(curl -s $U/app.js); [[ "$J" == *'"'"'send((M?"Q"+d.q[0]+"/"+d.q[1]+": ":"")+a)'"'"'* ]]'
check "QN2 Hide skips a question, remembered per question (#113)" 'J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); [[ "$J" == *'"'"'el("button","skip","Hide")'"'"'* && "$J" == *"localStorage.setItem(SK,\"1\")"* && "$J" == *"if(localStorage.getItem(SK)||W.length)d.ask=[]"* && "$C" == *"#ask .skip{"* ]]'
check "PW1 router-off chip: plain words, variable only in title (#955)" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(A.hint)ac.title=A.hint"* && "$J" == *"(A.state==\"off\"?\"\":\"Alarm: \")+x"* ]]'
check "PW2 clock and bell buttons have a visible label (#955)" 'H=$(curl -s $U/); [[ "$H" == *"</svg><span class=\"ulb\">Recent</span></button>"* && "$H" == *"<span class=\"ulb\">Updates</span>"* ]]'
check "PW3 hidden review buttons stay hidden: CSS gives [hidden] display:none (#955)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#gsubtn[hidden],#vfbtn[hidden]{display:none}"* ]]'
check "PW4 card state is a filled chip, not a bordered box (#955)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#meta span{font-weight:normal;color:var(--fg);background:var(--chipon);border:0;"* ]]'
check "CV4 reply bar flush with the bottom, no gap (#103)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#box{padding-bottom:0;"*"#foot{position:sticky;bottom:0"* && "$C" == *"env(safe-area-inset-bottom)"* ]]'
check "CV5 reply bar starts at the bottom while loading (#200)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#box{padding-bottom:0;display:flex;flex-direction:column;overflow:hidden}#box>*{flex-shrink:0}"* && "$C" == *"#foot{margin-top:auto}#foot{position:sticky"* ]]'
check "PV1 comment picture opens the big view, not GitHub (#201)" 'J=$(curl -s $U/app.js); [[ "$J" == *"function bigpic(src)"*"el(\"button\",\"bx\",\"x\")"*"v.id=\"bigpic\""* && "$J" == *"a.appendChild(im);im.onclick=function(e){e.preventDefault();e.stopPropagation();bigpic(this.src)}"* ]]'
check "PV2 big view: JS owns touch (touch-action none), pinch 0.4x..6x about the fingers (#201)" 'C=$(curl -s $U/app.css); J=$(curl -s $U/app.js); [[ "$C" == *"justify-content:center;touch-action:none;overflow:hidden}"* && "$J" == *"z.s=Math.min(6,Math.max(.4,g.s*m.d/g.m.d));z.x=m.x-g.cx-z.s*g.px"* ]]'
check "PV3 big view: one finger pans only when zoomed; tap zoomed = reset, tap 1x = close (#201)" 'J=$(curl -s $U/app.js); [[ "$J" == *"else if(z.s>1){z.x+=dx;z.y+=dy;ap()}"* && "$J" == *"if(mv)return;if(z.s>1){z={s:1,x:0,y:0};ap();return}v.remove()"* ]]'
check "PV4 big view closes on swipe down at 1x (>120px) or pinch below 0.7x; fades while dragging (#201)" 'J=$(curl -s $U/app.js); [[ "$J" == *"else if(!g){z.y=Math.max(0,z.y+dy);ap()}"* && "$J" == *"if(!g&&(z.s<.7||(z.s<=1&&z.y>120&&!pts().length))){v.remove();return}"* && "$J" == *"v.style.opacity=z.s>1?\"\":String(Math.min(z.s,1-Math.min(.6,Math.max(0,z.y)/400)))"* ]]'
check "AN1 answered card leaves its Needs group at once, held 15 s (#218)" 'J=$(curl -s $U/app.js); [[ "$J" == *"function show(d){if(!Array.isArray(d))return;d=ansfix(d);"* && "$J" == *"if(!i.grp||!ANS[i.n]||t-ANS[i.n]>15000)return;"* && "$J" == *"grp:\"\",status:i.status==\"Waiting on user\"?\"Queued\":i.status"* && "$J" == *"if(r.ok){answered(n);"* && "$J" == *"localStorage.setItem(k,\"1\");answered(i.n);load(true)"* ]]'
check "CV3 reply box, Back and Send pinned to the bottom of the issue page (#100)" 'P=$(curl -s $U/); C=$(curl -s $U/app.css); [[ "$P" == *"<div id=\"foot\"><div id=\"picprev\" hidden>"*"</div><textarea id=\"text\""* && "$C" == *"#foot{position:sticky;bottom:0"* && "$C" == *"#frow{display:flex"* ]]'
check "HL1 wiki/sketch/chat links (#4227, no theme button #4776) in own row, not in h1 (one line)" 'P=$(curl -s $U/); [[ "$P" == *"</h1><nav id=\"links\"><a id=\"wikilink\" href=\"wiki/\">wiki</a> <a id=\"sketchlink\" href=\"sketch\">sketch</a> <a id=\"chatlink\" href=\"chat\">chat</a> <a id=\"askslink\" href=\"open-asks\">asks</a></nav>"* && "$P" != *"<h1>Claude todo <a"* ]] && curl -s $U/app.css | grep -q "#links a{"'
check "TT1 top.js: button shows after scroll, taps to top (#95)" 'J=$(curl -s $U/top.js); [[ "$J" == *"b.id=\"totop\""* && "$J" == *"b.hidden=y<300"* && "$J" == *"scrollTo({top:0,behavior:\"smooth\"})"* && "$J" == *"aria-label"* ]]'
check "TT2 list, chat and sketch load top.js" 'n=0; for q in / /chat /sketch; do curl -s $U$q | grep -q "<script src=\"top.js\"></script>" && n=$((n+1)); done; [ $n = 3 ]'
check "TT3 css: fixed lower right, under sheets" 'curl -s $U/app.css | grep -q "#totop{position:fixed;right:1em;bottom:1.5em;z-index:5"'
check "TT4 break: top.js is JS, near path 404" '[ "$(curl -s -o /dev/null -w "%{content_type}" $U/top.js)" = "text/javascript; charset=utf-8" ] && [ "$(curl -s -o /dev/null -w "%{http_code}" $U/top.jsx)" = 404 ]'
check "FH1 list header sticks; search back on scroll up (#175)" 'C=$(curl -s $U/app.css); curl -s $U/ | grep -q "class=\"dark list\"><h1 id=\"apphdr\" class=\"hdr\">" && [[ "$C" == *"body.list h1{position:sticky;top:0;"* && "$C" == *"body.list #sbar{position:sticky;top:calc(var(--hh,2.6em) + var(--lh,0px) + var(--ah,0px) + var(--uh,0px));"* ]]'
check "FL1 links row floats under the title (#214)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#links{position:sticky;top:var(--hh,2.6em);"* && "$C" != *"}#sbar{position:relative}"* ]]'
check "FL4 usage line floats under the links row, search under it (#446)" 'C=$(curl -s $U/app.css); J=$(curl -s $U/top.js); [[ "$C" == *"body.list #usage{position:sticky;top:calc(var(--hh,2.6em) + var(--lh,0px) + var(--ah,0px));z-index:4;background:var(--bg);"* && "$C" == *"top:calc(var(--hh,2.6em) + var(--lh,0px) + var(--ah,0px) + var(--uh,0px));z-index:4;"* && "$J" == *"setProperty(\"--uh\",us.offsetHeight"* ]]'
check "FL2 setting hides search on scroll down, off by default (#214)" 'P=$(curl -s $U/); C=$(curl -s $U/app.css); J=$(curl -s $U/top.js); [[ "$P" == *"id=\"shide\"> Hide search bar while scrolling down"* && "$C" == *"body.list.shide:not(.sup) #sbar{position:relative}"* && "$J" == *"localStorage.getItem(\"shide\")==\"on\""* ]]'
check "FL3 header height counts the links row (#214)" 'curl -s $U/top.js | grep -q "setProperty(\"--lh\",lk.offsetHeight"'
check "FS1 status lines no longer float: #cstat is plain flow, holds idle ones (#251 -> #400)" 'C=$(curl -s $U/app.css); J=$(curl -s $U/top.js); [[ "$C" != *"body.list #cstat{position:sticky"* && "$C" != *"body.list.shide:not(.sup) #cstat{"* && "$J" == *"setProperty(\"--sh\",sb.offsetHeight"* ]]'
check "FS2 status lines solid, muted color, .9em, no see-through (#251, #255 v2)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#cstat{font-size:var(--fs-m);color:var(--muted);"* ]] && ! grep -Eq "#cstat[^{]*\{[^}]*opacity" <<<"$C"' 
check "AT1 working Claude's block goes on its Now card; idle/stopped stay in #cstat; show() hands blocks back first (#400)" 'J=$(curl -s $U/app.js); [[ "$J" == *"function attach(){"* && "$J" == *"N.insertBefore(c,li)"* && "$J" == *"if(!one&&!b.idle)c.dataset.on=\"1\""* && "$J" == *"\$(\"cstat\").appendChild(c)});L.textContent=\"\""* && "$J" == *"row(i,L,nw)});NOWD=true;attach();filter();"* && "$J" == *"if(c[k].tagName!=\"LI\"||c[k].classList.contains(\"grp\"))continue"* ]]'
# #621: status blocks must survive a list render or a failed fetch, and a busy block with no Now card is red on top (string checks: no JS runtime in CI)
check "AT3 guard skips only when every block of the status is in the page, not on any .cb (#621)" 'J=$(curl -s $U/app.js); [[ "$J" == *"function cmiss(){return LASTB.some("* && "$J" == *"if(k==CSK&&!cmiss())return;"* && "$J" != *"if(k==CSK&&(!B.length||document.querySelector"* ]]'
check "AT4 list render redraws status blocks when one is missing (#621)" 'J=$(curl -s $U/app.js); [[ "$J" == *"NOWD=true;attach();filter();if(cmiss()){CSK=\"\";cstat()}"* ]]'
check "AT5 status fetch: non-200 throws, failure keeps blocks, shows retrying, one 5 s timer (#621)" 'J=$(curl -s $U/app.js); [[ "$J" == *"fetch(\"api/status\").then(function(r){if(!r.ok)throw r.status;return r.json()})"* && "$J" == *"function cretry(){CSK=\"\";chint();"* && "$J" == *"function chint(){var S=\$(\"cstat\");if(!S.querySelector(\".retry\"))"* && "$J" == *"\"status: retrying\""* && "$J" == *"if(!CRT)CRT=setTimeout(function(){CRT=0;cstat()},5000)"* ]]'
check "AT6 busy block with no Now card: red, 'no Now card' in the first row (no extra row), on top under the alarm; cleared when its card appears (#621)" 'J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); [[ "$J" == *"else if(NOWD){c.classList.add(\"nocard\")"* && "$J" == *"S.insertBefore(c,al?al.nextSibling:S.firstChild)"* && "$J" == *"\" - no Now card\""* && "$J" == *"c.classList.remove(\"nocard\")"* && "$C" == *"#cstat .cb.nocard{background:var(--stop);color:var(--on-accent)"* ]]'
check "AT2 attached block: same colors, no gap above its card, square joint (#400)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#nowl .cb[data-w]{padding:.1em .4em;"*"margin-bottom:0;border-bottom:0;border-radius:var(--r-s) var(--r-s) 0 0}#nowl .cb[data-w]+li[data-w]{border-top-left-radius:0;border-top-right-radius:0}"* ]]'
check "NC1 Now view tight: rows .35em pad, 44px min height, 3px gap, 1.2 header lines (#543)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#nowl li{padding:.35em .4em;min-height:44px;box-sizing:border-box}#nowl li[data-w]{margin-bottom:3px}#nowl .cb .cr{line-height:1.2}"* ]]'
check "FH2 scroll up: back-to-top grows a label (#175)" 'J=$(curl -s $U/top.js); [[ "$J" == *"<span>back to top</span>"* && "$J" == *"Math.abs(d)<8)return"* && "$J" == *"b.classList.toggle(\"wide\",d<0)"* && "$J" == *"B.classList.toggle(\"sup\",d<0&&y>0)"* ]] && curl -s $U/app.css | grep -q "#totop span{display:none}#totop.wide{width:auto"'
check "FH3 list back-to-top: .5in higher, label+arrow 2pt bigger (#266)" 'C=$(curl -s $U/app.css); [[ "$C" == *"--fs-up2pt:calc(1em + 2pt)"* && "$C" == *"body.list #totop{bottom:calc(1.5em + .5in)}body.list #totop>*{font-size:var(--fs-up2pt)}"* ]]'
check "GR1 reply box grows with the text up to 30% of the screen (#179)" 'J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); [[ "$J" == *"Math.min(t.scrollHeight+2,innerHeight*.3)"* && "$J" == *"addEventListener(\"input\",grow)"* && "$C" == *"#text{max-height:30vh;overflow-y:auto"* ]]'
check "GR2 head title and foot are capped so comments keep room (#280)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#box>#head h2.open{display:block;max-height:30vh;overflow-y:auto}"* && "$C" == *"-webkit-line-clamp:2"* && "$C" == *"#box>#foot{max-height:35vh;overflow-y:auto}"* ]]'
check "SW1 swipe down closes all three sheets (#91)" 'J=$(curl -s $U/app.js); [[ "$J" == *"swipe(\"box\",\"close\",\"scr\")"* && "$J" == *"swipe(\"newbox\",\"newclose\")"* && "$J" == *"swipe(\"setbox\",\"setclose\")"* ]]'
check "SW2 only when scrolled to top; past 138px (90 + 0.5 in, #124) it closes, else snaps back" 'J=$(curl -s $U/app.js); [[ "$J" == *"function swipe("*"scrollTop>0"*"dy>138"*".click()"* && "$J" == *"style.transform=\"\""* ]]'
check "TF1 tapped issue darkens for half a second (#93)" 'J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); [[ "$J" == *"li.classList.add(\"tap\");setTimeout(function(){li.classList.remove(\"tap\")},500)"* && "$C" == *"#list li.tap,#pins li.tap{background:"* ]]'
check "Z1 sheets paint above list labels (opacity layers) (#92)" 'curl -s $U/app.css | grep -q "#modal,#newmodal,#setmodal{position:fixed;inset:0;z-index:10;"'
check "HB1 header buttons: same square box, centered icon (#90)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#new,#refresh,#gear,#chattab{font-size:var(--fs-2xl);"*"width:1.1em;height:1.1em;display:flex;align-items:center;justify-content:center"* ]]'
check "HB2 header icons in one group, centered in the free space, no right pile (#162)" 'P=$(curl -s $U/); C=$(curl -s $U/app.css); [[ "$P" == *"Claude todo</a><span id=\"hicons\"><button id=\"refresh\""*"</svg></button></span><div id=\"p0bar\" role=\"status\" hidden></div></h1>"* && "$C" == *"h1{font-size:var(--fs-xl);display:flex;align-items:center}#hicons{flex:1;display:flex;justify-content:center;gap:.9em}"* && "$C" != *"padding-right:12.5em"* && "$C" != *"#new{right:"* ]]'
check "ER1 reactions: one line, shrink by content (#94,#121)" 'C=$(curl -s $U/app.css); [[ "$C" == *".re{display:flex;flex-wrap:nowrap;gap:.2em}"* && "$C" == *".re button{flex:1 1 auto;min-width:0;"*"font-size:var(--fs-s)"* ]]'
check "TP1 tap opens the sheet at once, loading text (#93)" 'J=$(curl -s $U/app.js); O=${J#*function open_(n,t,st)\{}; [[ "$J" == *"open_(i.n,i.title)"* && "${O%%fetch(*}" == *"loading..."*"\$(\"modal\").hidden=false"* ]]'
check "AF1 + focuses title in the tap itself, before the labels fetch (#92, iOS keyboard)" 'curl -s $U/help.js | python3 -c "import sys; s=sys.stdin.read(); i=s.index(\"function open(\"); h=s[i:s.index(\"window.openNewIssue\",i)]; f=h.find(\"ntitle\\\").focus()\"); sys.exit(not(0<=f<h.find(\"fetch(\")))"'
check "G3 #127: dot if Claude's newest unseen (any column); open and close mark seen" 'J=$(curl -s $U/app.js); [[ "$J" == *"i.lc&&localStorage.getItem(\"seen\"+i.n)!=String(i.lc)?(i.grp==\"Needs approval\"?\"dot ap\":\"dot\"):\"nodot\""* && "$J" == *"function open_(n,t,st){if(n!=cur||t!==undefined)UNR=unr(n);seen(n);"* && "$J" == *"function closeSheet(){seen(cur);"* ]]'
check "G3b #127: first load marks cards outside the Needs groups read" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(!localStorage.getItem(\"seen2\")){d.forEach(function(i){if(!i.grp&&i.lc)localStorage.setItem(\"seen\"+i.n,String(i.lc))});localStorage.setItem(\"seen2\",\"1\")}"* ]]'
check "G3c #131: good edit and reply clear box and draft" 'J=$(curl -s $U/app.js); [[ "$J" == *"function cleared(n){\$(\"text\").value=\"\";localStorage.removeItem(\"draft\"+n);"* && "$J" == *"Send\";cleared(n);post(\"api/edit\""* && "$J" == *"\"sent\";cleared(n);"* ]]'
check "G2 list shows a header when the status changes (#87)" 'J=$(curl -s $U/app.js); [[ "$J" == *"var h=i.grp||i.status||\"Queued\";if(h!=g)"* && "$J" != *"i.status!=g"* && "$J" == *"el(\"li\",\"grp\""* ]] && curl -s $U/app.css | grep -q "li.grp{"'
# #228: tapping a group header folds its cards
check "FD1 #228 group header is a real button (type, aria-expanded), used for list, Now and Pinned" 'J=$(curl -s $U/app.js); [[ "$J" == *"function grp(h){var li=el(\"li\",\"grp\"),b=el(\"button\",\"gb\");li.dataset.g=h;b.type=\"button\";b.setAttribute(\"aria-expanded\",\"true\")"* && "$J" == *"L.appendChild(grp(h))"* && "$J" == *"Nw.appendChild(grp(\"Now\"))"* && "$J" == *"Pn.appendChild(grp(\"Pinned\"))"* && "$J" != *"el(\"li\",\"grp\","* ]]'
check "FD2 #228 fold kept in localStorage; filter() (runs after every render) hides folded cards in all three lists" 'J=$(curl -s $U/app.js); [[ "$J" == *"localStorage.setItem(\"fold\",JSON.stringify(F));filter()"* && "$J" == *"F=folds(),f=false;"* && "$J" == *"li.hidden=!v||f;"* && "$J" == *"c[k].hidden=!w||f;"* && "$J" == *"if(g)ghd(g,n,f);"* && "$J" == *"if(c[0])ghd(c[0],m,f);"* ]]'
check "FD3 #228 header shows count + folded marker + aria state; 44 px tap target" 'J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); [[ "$J" == *"g.querySelector(\".gc\").textContent=\"(\"+n+\")\";g.firstChild.setAttribute(\"aria-expanded\",f?\"false\":\"true\");if(f)g.dataset.f=\"1\";else delete g.dataset.f"* && "$C" == *".gb{display:flex;"*"min-height:44px"* && "$C" == *"li.grp[data-f] .gm{transform:rotate(-45deg)"* ]]'
check "2b modal header: close + title + link in one sticky block" 'echo "$page" | grep -q "<div id=\"head\"><button id=\"close\">" && curl -s $U/app.css | grep -q "#head,#nhead,#shead{position:sticky"'
out=$(curl -s $U/api/issue/2)
check "3 issue: last 5 comments, newest last, marker parsed to buttons and hidden" 'echo "$out" | python3 -c "import json,sys; d=json.load(sys.stdin); c=d[\"comments\"]; assert len(c)==5 and c[-1][\"body\"]==\"[claude] ok?\" and d[\"ask\"]==[\"yes\",\"later\",\"no\",\"Explain first\"]"'
out=$(curl -s $U/api/issue/2 | python3 -c "import json,sys; d=json.load(sys.stdin); print(d[\"p\"], d[\"status\"])")
check "MR1 issue API: priority + status; Waiting reads Needs decision like the list (#189)" '[ "$out" = "3 Needs decision" ]'
out=$(curl -s $U/api/issue/8 | python3 -c "import json,sys; d=json.load(sys.stdin); print(d[\"p\"], d[\"status\"])")
check "MR2 label P1, not on board -> Queued (#189)" '[ "$out" = "1 Queued" ]'
out=$(curl -s $U/api/issue/40 | python3 -c "import json,sys; print(json.load(sys.stdin)[\"status\"])")
check "MR6 closed issue not in the Done cache reads Done (#213)" '[ "$out" = Done ]'
out=$(curl -s $U/api/issue/11 | python3 -c "import json,sys; print(json.load(sys.stdin)[\"status\"])")
check "MR5 open question (not Waiting) also reads Needs decision (#189)" '[ "$out" = "Needs decision" ]'
out=$(curl -s $U/api/issue/12 | python3 -c "import json,sys; print(\" | \".join(c[\"author\"]+\":\"+c[\"body\"] for c in json.load(sys.stdin)[\"comments\"]))")
check "AU1 author per message, first tag wins and is cut (#190)" '[ "$out" = "user2:[user1] hi | claude:[claude] [user1] q | user1:old | guest:x" ]'
check "AU2 details label shows the author (#190)" 'curl -s $U/app.js | grep -qF "el(\"small\",\"\",(c.author||c.who)+\" \"+tm(c.at))"'
out=$(COMMS_PEOPLE="10.0.0.2=user1 10.0.0.3=user2 10.0.0.4=claude" STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
print(m.tagged('10.0.0.3','[user1] hi'), '|', m.who_posts('10.0.0.9'), '|', m.who_posts('10.0.0.4'), '|', m.author_of(m.tagged('10.0.0.3','[user1] hi')))" "$S" 2>&1)
check "AU3 map: address -> name; unknown -> guest; claude not allowed (#190)" '[ "$out" = "[user2] [user1] hi | guest | guest | user2" ]'
check "MR3 one row: P (menu, #577), status, link on the right (#189)" 'echo "$page" | grep -q "<div id=\"mrow\"><div id=\"meta\"><select id=\"mp\" aria-label=\"Priority\" hidden>.*</select><span id=\"ms\"></span></div><span id=\"mpin\"></span><button id=\"sumb\"[^>]*>Summarize</button><a id=\"gh\" target=\"_blank\" rel=\"noopener\">view in GitHub</a>" && curl -s $U/app.js | grep -qF "prset(d.p);\$(\"ms\").textContent=d.status;"'
check "MR4 row spread, bigger text (#189)" 'C=$(curl -s $U/app.css); [[ "$C" == *"#mrow{display:flex;flex-wrap:wrap;justify-content:space-between"* && "$C" == *"#meta{display:flex;gap:.6em;font-size:var(--fs-l)}"* && "$C" == *"#meta span{font-weight:normal;color:var(--fg)"* && "$C" == *"#gh{white-space:nowrap;margin-left:auto}"* ]]'
lm() { python3 -c "import json,sys; d=json.load(sys.stdin); c=d[\"comments\"]; print(d[\"total\"], len(c), c[0][\"body\"], c[-1][\"body\"])"; }
out=$(curl -s "$U/api/issue/8" | lm)
check "LE1 default: last 5 of 151, total from all pages (#124)" '[ "$out" = "151 5 m145 m149" ]'
out=$(curl -s "$U/api/issue/8?show=15" | lm)
check "LE2 show=15: 10 earlier added (#124)" '[ "$out" = "151 15 m135 m149" ]'
out=$(curl -s "$U/api/issue/8?show=9999" | lm)
check "LE3 show clamps: 9999 -> all 151 (#124)" '[ "$out" = "151 151 start m149" ]'
out=$(curl -s "$U/api/issue/8?show=0" | lm)
check "LE4 show clamps: 0 -> 5 (#124)" '[ "$out" = "151 5 m145 m149" ]'
# #257: open at the oldest unread Claude message (browser test:
# take-screenshots.py oldest_unread). Marker read before seen(n).
check "OU1 open: unread marker read before marking seen; paging to 500; pin under header (#257)" 'J=$(curl -s $U/app.js); [[ "$J" == *"function open_(n,t,st){if(n!=cur||t!==undefined)UNR=unr(n);seen(n);"* && "$J" == *"var u=unreadAt(d.comments,UNR,SHOW<500?MORE:0);if(u==-2){SHOW=Math.min(500,SHOW+50);"* && "$J" == *"PIN.getBoundingClientRect().top-\$(\"scr\").getBoundingClientRect().top"* && "$J" == *"r=m||\"\""* ]]'
check "OU2 nothing unread holds the bottom; re-pin when the box resizes (#368)" 'J=$(curl -s $U/app.js); [[ "$J" == *"else if(st!=null)B.scrollTop=st;else{PIN=\"end\";pin()}"* && "$J" == *"new ResizeObserver(pin).observe(\$(\"scr\"))"* ]]'
check "LE5 app: scroll to top loads more, keeps place (#124)" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(this.scrollTop<=0)earlier()"* && "$J" == *"B.scrollTop=B.scrollHeight-KEEPB"* && "$J" == *"Load earlier (\"+MORE+\" more)"* ]]'
q5=$(curl -s $U/api/issue/5); q6=$(curl -s $U/api/issue/6); q7=$(curl -s $U/api/issue/7)
aq() { python3 -c "import json,sys; d=json.loads(sys.argv[1]); print(d[\"ask\"], d[\"q\"])" "$1"; }
out="$(aq "$q5") / $(aq "$q6") / $(aq "$q7")"
check "AQ1 2 questions, no answer: buttons of question 1 (#101)" '[ "$(aq "$q5")" = "['"'"'a'"'"', '"'"'b'"'"', '"'"'Explain first'"'"'] [1, 2]" ]'
check "AQ2 one answer: buttons move to question 2 (#101)" '[ "$(aq "$q6")" = "['"'"'yes'"'"', '"'"'no'"'"', '"'"'Explain first'"'"'] [2, 2]" ]'
check "AQ3 both answered: no buttons (#101)" '[ "$(aq "$q7")" = "[] [0, 0]" ]'
check "AQ4 page labels \"Question k of N\" (#101)" 'curl -s $U/app.js | grep -q "\"Question \"+d.q\[0\]+\" of \"+d.q\[1\]"'
check "AQ5 #248 sends in flight survive redraws: bubble re-added, buttons hidden, failure redraws" 'J=$(curl -s $U/app.js); [[ "$J" == *"W.forEach(function(e){C.appendChild(e.P=pend(e.show))});if(st!=null&&LT<1e9&&d.total>LT)JUMPN+=d.total-LT;LT=d.total;"* && "$J" == *"if(localStorage.getItem(SK)||W.length)d.ask=[];"* && "$J" == *"(PEND[n]=PEND[n]||[]).push(e);"* && "$J" == *"keep(n,text);if(!\$(\"modal\").hidden&&cur==n)open_(n,undefined,\$(\"scr\").scrollTop)}"* ]]'
TOK=$(curl -s $U/ | sed -n 's/.*data-token="\([^"]*\)".*/\1/p')
out=$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d '{"n":2,"text":"yes","token":"wrong"}' $U/api/reply)
check "4 wrong token: 403, nothing posted" '[ "$out" = 403 ] && [ ! -e "$POSTED" ]'
out=$(curl -s -o /dev/null -w '%{http_code}' -H "Origin: http://evil.example" -H 'Content-Type: application/json' -d "{\"n\":2,\"text\":\"yes\",\"token\":\"$TOK\"}" $U/api/reply)
check "5 foreign Origin: 403" '[ "$out" = 403 ] && [ ! -e "$POSTED" ]'
out=$(curl -s -o /dev/null -w '%{http_code}' -H "Origin: $U" -H 'Content-Type: application/json' -d "{\"n\":2,\"text\":\"yes\",\"token\":\"$TOK\"}" $U/api/reply)
check "6 good reply: posted to issue 2 as plain text" '[ "$out" = 200 ] && grep -q "repos/o/r/issues/2/comments" "$POSTED" && grep -q "body=\[user1\] yes" "$POSTED"'
w=0; until grep -qx "answered 2" "$T/board.log" 2>/dev/null || [ $w -ge 50 ]; do sleep 0.1; w=$((w+1)); done
check "6b reply moves the card out of Waiting at once (#128); a refused one did not" 'grep -cx "answered 2" "$T/board.log" | grep -qx 1'
n3=$(grep -c . "$T/calls"); curl -s -o /dev/null $U/api/list; n4=$(grep -c . "$T/calls")
check "SR9 a write (reply) clears the list cache (#86)" '[ $((n4-n3)) = 2 ]'
# #207: long replies: up to REPLY_MAX chars, sent to gh on stdin,
# never cut; longer is refused (413) and nothing is posted.
lr() { python3 -c 'import json,sys; c=chr(int(sys.argv[2],16)); print(json.dumps({"n":2,"text":c*int(sys.argv[1]),"token":sys.argv[3]}))' "$1" "$2" "$TOK" > "$T/lr"; curl -s -o /dev/null -w '%{http_code}' -H "Origin: $U" -H 'Content-Type: application/json' --data-binary @"$T/lr" "$U/api/$3"; }
rm -f "$POSTED"; out=$(lr 60000 78 reply)
check "LR1 #207 60000-char reply: posted whole, via stdin" '[ "$out" = 200 ] && python3 -c "import json,sys; a=json.loads(open(sys.argv[1]).read()); assert \"--input\" in a and a[-1]==\"body=[user1] \"+\"x\"*60000" "$POSTED"'
rm -f "$POSTED"; out=$(lr 60001 78 reply)
check "LR2 #207 60001 chars: 413, nothing posted" '[ "$out" = 413 ] && [ ! -e "$POSTED" ]'
rm -f "$POSTED"; out=$(lr 15000 1f600 reply)
check "LR3 #207 4-byte chars (60 KB, over the old 20 KB read): posted whole" '[ "$out" = 200 ] && python3 -c "import json,sys; a=json.loads(open(sys.argv[1]).read()); assert a[-1]==\"body=[user1] \"+chr(0x1f600)*15000" "$POSTED"'
rm -f "$POSTED"; python3 -c 'import json,sys; print(json.dumps({"n":2,"text":"x"*300000,"token":sys.argv[1]}))' "$TOK" > "$T/lr"; out=$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' --data-binary @"$T/lr" $U/api/reply)
check "LR4 #207 request over the byte limit: 413, not a partial read" '[ "$out" = 413 ] && [ ! -e "$POSTED" ]'
rm -f "$POSTED"; python3 -c 'import json,sys; print(json.dumps({"title":"t","prio":"P3","project":"x","body":"x"*60001,"token":sys.argv[1]}))' "$TOK" > "$T/lr"; out=$(curl -s -o /dev/null -w '%{http_code}' -H "Origin: $U" -H 'Content-Type: application/json' --data-binary @"$T/lr" $U/api/new)
check "LR5 #207 new issue body over 60000: 413, nothing posted" '[ "$out" = 413 ] && [ ! -e "$POSTED" ]'
check "LR6 #207 app says too long and keeps the text" 'J=$(curl -s $U/app.js); [[ "$J" == *"r.status==413?\"too long (max 60000 characters): text kept, shorten it\""* ]]'
# #69: emoji reactions
out=$(curl -s $U/api/issue/2)
check "R1 issue: comment id + reaction counts" 'echo "$out" | python3 -c "import json,sys; c=json.load(sys.stdin)[\"comments\"][-1]; assert c[\"id\"]==777 and c[\"re\"][\"heart\"]==2 and c[\"re\"][\"eyes\"]==0"'
rp() { curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "$1" $U/api/react; }
rm -f "$POSTED"
out=$(rp '{"n":2,"id":777,"content":"heart","token":"wrong"}')
check "R2 react, wrong token: 403, nothing posted" '[ "$out" = 403 ] && [ ! -e "$POSTED" ]'
out=$(rp "{\"n\":2,\"id\":777,\"content\":\"evil\",\"token\":\"$TOK\"}")
check "R3 react, unknown reaction: 400" '[ "$out" = 400 ] && [ ! -e "$POSTED" ]'
out=$(rp "{\"n\":2,\"id\":\"../x\",\"content\":\"heart\",\"token\":\"$TOK\"}")
check "R4 react, id not a number: 400 (no path tricks)" '[ "$out" = 400 ] && [ ! -e "$POSTED" ]'
out=$(rp "{\"n\":2,\"id\":777,\"content\":\"heart\",\"token\":\"$TOK\"}")
check "R5 react on a comment: posted to its reactions URL" '[ "$out" = 200 ] && grep -q "repos/o/r/issues/comments/777/reactions" "$POSTED" && grep -q "content=heart" "$POSTED"'
out=$(rp "{\"n\":2,\"id\":\"body\",\"content\":\"+1\",\"token\":\"$TOK\"}")
check "R6 react on the issue text: issue reactions URL" '[ "$out" = 200 ] && grep -q "repos/o/r/issues/2/reactions" "$POSTED"'
check "NB1 new-issue details box 3 rows: Create fits with the Project row (#176)" 'curl -s $U/help.js | grep -q "<textarea id=\"nbody\" rows=\"3\""'
rm -f "$POSTED"; out=$(rp "{\"n\":2,\"id\":777,\"content\":\"+1\",\"token\":\"$TOK\"}")
check "R7 #247 tap a reaction I already added: removed (DELETE its id)" '[ "$out" = 200 ] && grep -q "\"DELETE\", \"repos/o/r/issues/comments/777/reactions/55\"" "$POSTED"'
rm -f "$POSTED"; out=$(curl -s -H 'Content-Type: application/json' -d "{\"n\":2,\"id\":\"body\",\"content\":\"heart\",\"token\":\"$TOK\"}" $U/api/react)
check "R8 #247 new reaction: added, nothing deleted" '[ "$out" = "{\"ok\": true, \"removed\": false}" ] && ! grep -q DELETE "$POSTED"'
check "R9 #247 GitHub 200 vs 201 decides, audited as unreact" 'grep -q "\"unreact\"" "$T/st/app-audit.jsonl"'
check "RI1 reaction count shows at once, undone on failure (#184)" 'J=$(curl -s $U/app.js); [[ "$J" == *'"'"'react(c.id,r[0],b,r[1])'"'"'* && "$J" == *'"'"'if(w!="on"){b.className="on";b.textContent=e+" "+((+o.split(" ")[1]||0)+1)}'"'"'* && "$J" == *'"'"'if(!r.ok)throw r.status;open_(cur,undefined,st)}).catch(function(x){'"'"'* && "$J" == *'"'"'b.className=w;b.textContent=o;'"'"'* ]]'
check "R8 all 8 reactions under each comment; answer buttons colored green/browns (#236)" '! curl -s $U/ | grep -q picker && curl -s $U/app.js | grep -q "function tone" && curl -s $U/app.css | grep -q "#ask .mid{background:var(--mid)}#ask .no{background:var(--no)}" && [ "$(curl -s $U/app.css | grep -o "#7a5535" | wc -l)" = 1 ] && ! curl -s $U/app.css | grep -q "a8862a\|93602f"'
# #3239 Scores screen S1: four cards in order, "no data", "stale", no total
sc() { curl -s $U/scores | grep -o 'id="score-[a-z]*"' | tr -d '\n'; }
rm -f "$T/report.json"; SC=$(curl -s $U/scores)
check "SCR1a four cards in order safety flow honesty cost" '[ "$(sc)" = "id=\"score-safety\"id=\"score-flow\"id=\"score-honesty\"id=\"score-cost\"" ]'
check "SCR1b report.json missing: no data four times, no 0" '[ "$(echo "$SC" | grep -o "no data" | wc -l)" = 4 ] && ! echo "$SC" | grep -q ">0<"'
printf '{"ts":"2020-01-01T00:00:00Z","scores":{"safety":{"status":"stale"},"flow":{"status":"stale"},"honesty":{"status":"stale"},"cost":{"status":"stale"}}}' > "$T/report.json"; SC=$(curl -s $U/scores)
check "SCR1c stale: the word stale on all four cards" '[ "$(echo "$SC" | grep -o "class=\"note\">stale" | wc -l)" = 4 ]'
printf '{"scores":{"safety":{"status":"ok","values":{"leaks":2,"total":9,"week_ago_leaks":3}},"flow":{"status":"ok","values":{"n":"<b>"}},"honesty":{"status":"no data"},"cost":{"status":"ok","values":{"usd":1.5}}}}' > "$T/report.json"; SC=$(curl -s $U/scores)
check "SCR1d ok values shown, escaped, week-ago gray; honesty no data" 'echo "$SC" | grep -q "leaks: 2" && echo "$SC" | grep -q "n: &lt;b&gt;" && echo "$SC" | grep -q "class=\"prev\"" && [ "$(echo "$SC" | grep -o "no data" | wc -l)" = 1 ]'
check "SCR1e no total text on the page" '! echo "$SC" | grep -qi total'
check "SCR1f page fits 390 px: viewport meta, wrapping css" 'echo "$SC" | grep -q "width=device-width" && curl -s $U/app.css | grep -q "#scores{max-width:100%;overflow-wrap:anywhere}"'
# Sections 2..6 live in lib/serve-parts (#1048, shellcheck memory).
# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$(dirname "$0")/lib/serve-parts/part2.sh"
# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$(dirname "$0")/lib/serve-parts/part3.sh"
# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$(dirname "$0")/lib/serve-parts/part4.sh"
# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$(dirname "$0")/lib/serve-parts/part5.sh"
# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$(dirname "$0")/lib/serve-parts/part6.sh"
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
