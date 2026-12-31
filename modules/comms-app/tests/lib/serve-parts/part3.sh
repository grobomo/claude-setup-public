# shellcheck shell=bash
# Part 3 of test_serve_comms_app.sh, sourced by it (#1048): one
# file of 1900 lines made shellcheck use 400+ MB. Same shell, same
# variables; shellcheck sees each part alone, so SC2154 is off.
# shellcheck disable=SC2016,SC2034,SC2086,SC2154,SC2317,SC2329
# chat: inline docs, checked the same way
dj() { python3 -c 'import base64,json,sys
n,r,t=sys.argv[1:4]; print(json.dumps({"text":"look","docs":[{"name":n,"data":base64.b64encode(r.encode()).decode()}],"token":t}))' "$@"; }
rm -f "$CL_ARGS"; out=$(dj "n.pdf" "<html>" "$TOK" | curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d @- $U/api/chat)
check "F12 chat: a .pdf holding HTML is refused, Claude not run" '[ "$out" = 400 ] && [ ! -e "$CL_ARGS" ]'
out=$(dj "n.txt" "hello" "$TOK" | curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d @- $U/api/chat)
check "F13 chat: a text file is passed to the receptionist as a path (.txt, 0600)" '[ "$out" = 200 ] && python3 -c "import json,sys; a=json.load(open(sys.argv[1]))[\"argv\"]; p=a[a.index(\"-p\")+1]; assert \"/pics/chat-\" in p and \".txt\" in p" "$CL_ARGS" && ls $T/st/chat-pics/*.txt >/dev/null'
rm -rf "$T/st/chat-pics" "$CL_ARGS" "$T/st/receptionist-chats.jsonl"  # leave the chat tests a clean state
check "F14 client: one picker (image/* plus the types), chips with name, size and x in all three pages" 'A=$(curl -s $U/app.js); H=$(curl -s $U/help.js); C=$(curl -s $U/chat.js); [[ "$H" == *"window.fileKit={accept:\"image/*,.pdf,.txt,.md,.log,.csv,.json,.yaml,.yml,.conf\""* && "$H" == *"x.className=\"fx\";x.textContent=\"x\""* && "$A" == *"window.fileKit.chip(e.fname,e.size"* && "$H" == *"window.fileKit.chip(e.fname,e.size"* && "$C" == *"window.fileKit.chip(e.name,e.size"* && "$A" == *"files:fl.length?fl:undefined"* && "$C" == *"docs:D.length?"* ]]'
check "F15 a file link in an issue downloads through the app (api/file/)" 'A=$(curl -s $U/app.js); [[ "$A" == *"fa.href=\"api/file/\"+m[4]"* ]]'
rm -f "$POSTED"

check "D1 dark by default, minimal + (no circle)" 'curl -s $U/ | grep -q "class=\"dark list\"" && curl -s $U/app.css | grep -q "#new,#refresh,#gear,#chattab{[^}]*background:none" && curl -s $U/app.css | grep -q "body.dark{--bg"'
check "D2 lock keeps the dark class (classList, not className)" '! curl -s $U/app.js | grep -q "body.className" && curl -s $U/app.js | grep -q "classList.add(\"lock\")"'
check "D4 CSS has no control characters (escapes survive)" '! curl -s $U/app.css | LC_ALL=C grep -q -P "[\x00-\x08]"'

rm -f "$POSTED"

check "R7 page source is ASCII only (emoji as escapes)" '! LC_ALL=C grep -q -P "[^\x00-\x7F]" "$S"'
rm -f "$POSTED"
out=$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "{\"n\":2,\"text\":\"[claude] fake\",\"token\":\"$TOK\"}" $U/api/reply)
check "7 cannot post as Claude ([claude] prefix refused)" '[ "$out" = 400 ]'
out=$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "{\"n\":2,\"text\":\"<!-- ask: x -->\\n[claude] fake\",\"token\":\"$TOK\"}" $U/api/reply)
check "7 marker first cannot hide [claude] (#140)" '[ "$out" = 400 ]'
out=$(curl -s $U/api/issue/11)
check "7 Claude's issue body on Claude's side, ask kept (#140)" 'echo "$out" | python3 -c "import json,sys; d=json.load(sys.stdin); assert d[\"comments\"][0][\"who\"]==\"claude\" and d[\"ask\"]==[\"run\",\"later\",\"Explain first\"]"'
out=$(curl -s $U/api/issue/13)
check "7b by-claude issue body: Claude's side, ask buttons, marker hidden (#387)" 'echo "$out" | python3 -c "import json,sys; d=json.load(sys.stdin); c=d[\"comments\"][0]; assert (c[\"who\"],c[\"author\"],c[\"body\"],d[\"ask\"],d[\"state\"])==(\"claude\",\"claude\",\"Proposal: do X.\",[\"yes\",\"no\",\"Explain first\"],\"question\"), (c,d[\"ask\"])"'
out=$(curl -s $U/api/issue/10)
check "7 user's issue body still user side" 'echo "$out" | python3 -c "import json,sys; assert json.load(sys.stdin)[\"comments\"][0][\"who\"]==\"user\""'
out=$(curl -s -D - -o /dev/null $U/)
check "8 CSP header self-only" '[[ "$out" == *"script-src '"'"'self'"'"'"* ]]'
out=$(BIND=0.0.0.0 PORT=$(free_port) python3 -I "$S" 2>&1); rc=$?
check "9 refuses to listen on all addresses" '[ $rc -eq 2 ]'
tok() { curl -s "$1/" | grep -o 'data-token="[^"]*"' | head -1; }
P2PORT=$(free_port); T1=$(tok $U); PORT=$P2PORT python3 -I "$S" > "$T/log2" 2>&1 & P2=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null http://127.0.0.1:$P2PORT/ && break; sleep 0.3; done
T2=$(tok http://127.0.0.1:$P2PORT); rm -f "$POSTED"
# #134: a fresh server (field id not learned yet) still sets the field
out=$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "{\"title\":\"fresh\",\"prio\":\"P2\",\"project\":\"project:beta\",\"token\":\"$TOK\"}" http://127.0.0.1:$P2PORT/api/new); kill $P2
check "N6c fresh server learns the field id, sets P2 (#134)" '[ "$out" = 200 ] && grep "issues/99/issue-field-values" "$POSTED" | grep -q "field_id\]=51030419\".*value\]=P2\""'
check "S1 page token survives a restart (private file, 600)" '[ -n "$T1" ] && [ "$T1" = "$T2" ] && [ "$(stat -c %a "$T/st/comms-app-token")" = 600 ]'
out=$(curl -s $U/app.js)
check "S2 answers kept: draft saved while typing, restored on open, kept on failure" '[[ "$out" == *"localStorage.setItem(\"draft\"+cur"* && "$out" == *"localStorage.getItem(\"draft\"+n)"* && "$out" == *".catch(function(){gone();"* && "$out" == *"function gone(){e.P.remove();"*"keep(n,text);"* ]]'
check "S3 first answer option (my pick) is always the green button" '[[ "$out" == *"var t=i?tone(a.toLowerCase()):\"yes\""* ]]'
out=$(grep -c 'comms-app: GET /api/list 200 [0-9]*ms' "$T/log")
check "L1 request log: method, path, status, ms (#103)" '[ "$out" -ge 1 ] && ! grep -q "token=" "$T/log"'
out=$(curl -s $U/app.js)
check "L2 keyboard closed after send and on close (#103)" '[[ "$out" == *"\$(\"text\").blur()"* && "$out" == *"document.activeElement.blur()"* ]]'
check "L3 late issue fetch after close does not reopen (#103)" '[[ "$out" == *"if(\$(\"modal\").hidden||cur!=n)return;"* ]]'
# #114: usage line above the search bar
UC=$T/st/usage-limits.csv; now=$(date +%s)
printf '%s,2.0,86.0,9\n%s,31.0,41.0,9\n' $((now-9000)) "$now" > "$UC"
check "US1 usage: last row, rounded (#114)" '[ "$(curl -s $U/api/usage)" = "{\"text\": \"31% 5hr / 41% week\"}" ]'
printf '%s,31.4,,9\n' $((now-7300)) > "$UC"
check "US2 usage: empty value ?, age shown when old (#114)" '[ "$(curl -s $U/api/usage)" = "{\"text\": \"31% 5hr / ? week (2h ago)\"}" ]'
# #447: weekday of the weekly reset (4th column) after "week"
r=$((now+200000)); rd=$(TZ=America/Chicago LC_ALL=C date -d @$r +%a)
printf '%s,31.0,68.0,%s\n' "$now" "$r" > "$UC"
check "US5 usage: week -> reset weekday (#447)" '[ "$(curl -s $U/api/usage)" = "{\"text\": \"31% 5hr / 68% week -> $rd\"}" ]'
printf '%s,31.0,68.0,%s\n' "$now" "$r" | cut -d, -f1-3 > "$UC"
check "US6 usage: no reset column -> no day (#447)" '[ "$(curl -s $U/api/usage)" = "{\"text\": \"31% 5hr / 68% week\"}" ]'
# 1765756800 = Mon 00:00 UTC = Sun 18:00 Chicago. TZ=UTC makes
# a server-local-zone bug show Mon.
out=$(TZ=UTC python3 -I -c "
import importlib.util as u, sys; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
print(m.reset_day('0', ['1765756800']))" "$S" 2>&1)
check "US7 reset day is Chicago, not server zone (#447)" '[ "$out" = " -> Sun" ]'
rm -f "$UC"
check "US3 usage: no file -> empty text (#114)" '[ "$(curl -s $U/api/usage)" = "{\"text\": \"\"}" ]'
check "US4 usage row sits above the search bar, filled on load (#114, #956)" 'P=$(curl -s $U/); J=$(curl -s $U/app.js); [[ "$P" == *"<button id=\"usage\" type=\"button\" aria-expanded=\"false\" aria-controls=\"sdet\"></button><div id=\"sdet\"><a id=\"ustats\" href=\"stats\">Usage stats</a><div id=\"vstat\"></div><div id=\"stopslot\"></div></div><div id=\"sbar\">"* && "$J" == *"function load(fresh){usage();"* ]]'
# #323: cpu / ram / disk on the home page
check "SY1 first call: no cpu yet (no delta), ram 25%, disk % (#323)" '[[ "$(curl -s $U/api/sysstats)" =~ ^\{\"text\":\ \"ram\ 25%\ /\ disk\ [0-9]+%\"\}$ ]]'
printf 'cpu 125 0 125 850 100 0 0 0\n' > "$T/proc/stat"
check "SY2 cpu = busy share since last call: 50 of 200 = 25% (#323)" '[[ "$(curl -s $U/api/sysstats)" == "{\"text\": \"cpu 25% / ram 25% / disk "* ]]'
mv "$T/proc" "$T/proc.x"
check "SY3 /proc unreadable: only the disk part stays (#323)" '[[ "$(curl -s $U/api/sysstats)" =~ ^\{\"text\":\ \"disk\ [0-9]+%\"\}$ ]]'
mv "$T/proc.x" "$T/proc"
check "SY4 page fetches usage line and stat rows separately (#827)" 'J=$(curl -s $U/app.js); [[ "$J" == *"fetch(\"api/usage\")"* && "$J" == *"fetch(\"api/statrows\")"* && "$J" != *"join(\" | \")"* ]]'
# #827: one row per stat: this server, then VPS2
rows() { curl -s $U/api/statrows | python3 -I -c "import json,sys;print('; '.join(x['k']+'='+x['v'] for x in json.load(sys.stdin)['rows']))"; }
rm -rf "$T/st/host-stats"
printf 'cpu 125 0 125 850 100 0 0 0\n' > "$T/proc/stat"
R=$(rows)
check "SR1 no host file: one row per server (#827)" '[[ "$R" == "today="*"; this server=cpu "*" / ram 25% / disk "*"; second server=no data yet" ]]'
mkdir -p "$T/st/host-stats"
mv "$T/proc" "$T/proc.x"
check "SR5 /proc unreadable: this-server cpu/ram show ?" '[[ "$(rows)" == "today="*"; this server=cpu ? / ram ? / disk "* ]]'
mv "$T/proc.x" "$T/proc"
rm -rf "$T/st/host-stats"
# #139: minutes the user spends in the app
AF=$T/st/app-active.json
ap() { curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "$1" $U/api/active; }
out=$(ap '{"token":"wrong"}')
check "AC1 active, wrong token: 403, nothing stored (#139)" '[ "$out" = 403 ] && [ ! -e "$AF" ]'
o1=$(ap "{\"token\":\"$TOK\"}"); o2=$(ap "{\"token\":\"$TOK\"}")
nm=$(python3 -c 'import json,sys,time;print(len(json.load(open(sys.argv[1]))[time.strftime("%Y-%m-%d")]))' "$AF")
check "AC2 active: 200, mode 600, one entry per minute (#139)" '[ "$o1$o2" = 200200 ] && [ "$(stat -c %a "$AF")" = 600 ] && [ "$nm" -ge 1 ] && [ "$nm" -le 2 ]'
yt() { curl -s $U/stats | sed -n 's/.*<p id="stoday">Today: \([^<]*\)<.*/\1/p'; }
check "AC3 stats shows you N min today; header does not (#139)" '[ "$(yt)" = "you $nm min today" ] && [ "$(curl -s $U/api/usage)" = "{\"text\": \"\"}" ]'
printf '%s,31.0,41.0,9\n' "$(date +%s)" > "$UC"
check "AC4 usage line has no you part (#139)" '[ "$(curl -s $U/api/usage)" = "{\"text\": \"31% 5hr / 41% week\"}" ]'
rm -f "$UC"
echo 'not json' > "$AF"
o1=$(ap "{\"token\":\"$TOK\"}")
check "AC5 unreadable file: starts over, still 200 (#139)" '[ "$o1" = 200 ] && python3 -c "import json,sys;json.load(open(sys.argv[1]))" "$AF"'
python3 -c 'import json,sys;json.dump({"2001-01-%02d"%i if i<32 else "2001-02-%02d"%(i-31):[1] for i in range(1,71)},open(sys.argv[1],"w"))' "$AF"
ap "{\"token\":\"$TOK\"}" >/dev/null
check "AC6 keeps the last 60 days only (#139)" 'python3 -c "import json,sys,time;d=json.load(open(sys.argv[1]));assert len(d)==60 and time.strftime(\"%Y-%m-%d\") in d and \"2001-01-01\" not in d" "$AF"'
check "AC7 page pings only while visible and touched in 5 min; tab return counts (#139)" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(document.hidden||Date.now()-ACT>300000)return;"* && "$J" == *"function live(){if(document.hidden)return;active();"* && "$J" == *"if(!document.hidden){ACT=Date.now();live()}"* ]]'
# #139 step 2: gsu run time from gsu's log dirs
nm=$(python3 -c 'import json,sys,time;print(len(json.load(open(sys.argv[1]))[time.strftime("%Y-%m-%d")]))' "$AF")
G=$T/gsu/$(date +%Y%m%d)-120000; mkdir -p "$G" "$T/gsu/20010101-120000" "$T/gsu/$(date +%Y%m%d)-130000"
touch -d '-150 sec' "$G/start.stamp"; touch "$G/run.log" "$G/audit.md"
touch -d '-1 day' "$T/gsu/20010101-120000/start.stamp"
check "AC8 gsu: today's runs only, start to close, rounded up (#139)" '[ "$(yt)" = "you $((nm + 3)) min today (app $nm, gsu 3, 1 run)" ]'
G2=$T/gsu/$(date +%Y%m%d)-140000; mkdir -p "$G2"; touch -d '-90 sec' "$G2/start.stamp"; touch "$G2/run.log"
check "AC9 gsu: second run without audit ends at run.log (#139)" '[ "$(yt)" = "you $((nm + 4)) min today (app $nm, gsu 4, 2 runs)" ]'
# #139 step 3: user actions counted from the secretary DB (UTC times)
sq "alter table items add column kind text"; sq "alter table items add column created text"
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
sq "insert into items(id,kind,created) values(90,'comment','$now'),(91,'reaction','$now'),(92,'reminder','$now'),(93,'issue','2001-01-01T00:00:00Z'),(94,'comment','bad')"
check "AC10 actions: today's user kinds only, reminders and bad times skipped (#139)" '[ "$(yt)" = "you $((nm + 4)) min today (app $nm, gsu 4, 2 runs), 2 actions" ]'
mv "$T/gsu" "$T/gsu.off"; echo '{}' > "$AF"
check "AC11 actions alone: you: N actions today (#139)" '[ "$(yt)" = "you: 2 actions today" ]'
mv "$T/gsu.off" "$T/gsu"
# #139 step 4: /stats, 14 days, newest row first
td=$(date +%m-%d); yd=$(date -d yesterday +%m-%d)
yc=$(date -u -d "@$(date -d "yesterday 12:00" +%s)" +%Y-%m-%dT%H:%M:%SZ)
sq "insert into items(id,kind,created) values(95,'chat','$yc')"
echo "{\"$(date -d yesterday +%F)\": [1, 2, 3]}" > "$AF"
curl -s -D "$T/sh" $U/stats > "$T/stats"
check "AC12 stats page: html, svg chart, 14 day rows (#139)" 'grep -q "<svg id=\"schart\"" "$T/stats" && [ "$(grep -o "<tr><td>" "$T/stats" | wc -l)" = 14 ]'
check "AC13 stats today first: 4 min, app 0, gsu 4, 2 runs, 2 acts" 'grep -q "<table id=\"stab\"><tr><th>Day</th>.*</tr><tr><td>$td</td><td>4</td><td>0</td><td>4</td><td>2</td><td>2</td></tr><tr><td>$yd</td><td>3</td><td>3</td><td>0</td><td>0</td><td>1</td></tr>" "$T/stats"'
check "AC14 stats: strict CSP header, no inline script/style" 'grep -qi "^content-security-policy: default-src .none.; script-src .self.; style-src .self." "$T/sh" && ! grep -qi "<script>\|style=" "$T/stats"'
check "AC15 usage stats link (in the folded status details) goes to /stats (#956)" 'curl -s $U/ | grep -q "<a id=\"ustats\" href=\"stats\">Usage stats</a>"'
# #193 step 2: /schedule, every timer grouped, failed first
SC0=$(wc -l < "$T/sched_calls" 2>/dev/null || echo 0)  # #881: earlier checks (PC8) may have run it already
curl -s -D "$T/sch" "$U/schedule?v=list" > "$T/sched"; curl -s $U/schedule > "$T/sched_cal"
check "SC1 schedule: FAILED group first, then the period" 'grep -q "<h2>FAILED</h2><ul class=\"sj\"><li class=bad><b>broke</b> exit-code.*<h2>daily 07:00</h2>" "$T/sched"'
check "SC2 schedule: names escaped, never run shows -" 'grep -q "<b>&lt;b&gt;x</b>" "$T/sched" && grep -q "last -, next " "$T/sched"'
check "SC3 schedule: repo timers not installed listed" 'grep -q "<h2>In repo, not installed</h2><ul class=\"sj\"><li>ghost.timer</li>" "$T/sched"'
check "SC4 schedule: strict CSP, no inline script/style" 'grep -qi "^content-security-policy: default-src .none.; script-src .self.; style-src .self." "$T/sch" && ! grep -qi "<script>\|style=" "$T/sched"'
check "SC6 schedule: why line, escaped; none when empty (#225)" 'grep -q "<span class=\"why\">Back up &lt;cfg&gt;</span>" "$T/sched" && [ "$(grep -o "class=\"why\"" "$T/sched" | wc -l)" = 1 ]'
check "SC7 help.js applies the saved text size on every page (#225)" 'curl -s $U/help.js | grep -q "getItem(\"textsize\");if(Z)B.style.fontSize=Z+\"px\""'
check "SC8 schedule: health checks under their row, escaped (#536)" 'grep -q "<b>run-health-checks</b> success <small>modules/m</small><br>last -, next [^<]*<br><small>- &lt;d&gt; every 15m at :10</small><br><span class=\"serr\">checks: bad &lt;x&gt;</span></li>" "$T/sched"'
check "SC5 schedule: 2 loads, at most 1 script run (30 s cache; #881: 0 if an earlier check just filled it)" '[ "$(( $(wc -l < "$T/sched_calls") - SC0 ))" -le 1 ] && [ "$(wc -l < "$T/sched_calls")" -ge 1 ]'
# #237: calendar views. Fixed clock, TZ pinned, so slots are known.
sc() { TZ=UTC STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
j=lambda n,s,nx: dict(job=n,scope='user',secs=s,next=nx*10**6,failed=False)
d={'jobs':[j('min',60,1000020),j('hr',3600,1000800),j('once',10**9,1001000),j('never',60,0),j('odd',120,1000050)]}
print(m.sched_calendar(d, sys.argv[2], int(sys.argv[3]) or None, 1000000))" "$S" "$@" 2>&1; }
out=$(sc 1h 0)
check "CA1 1h view: 12 five-min slots from the slot holding now; repeats strip, no unscheduled job (#508)" '[ "$(grep -o "<h2>" <<<"$out" | wc -l)" = 1 ] && [[ "$out" == "<p>Mon 12 Jan 13:45 - Mon 12 Jan 14:45."*"<ul class=\"sj rep\"><li>every 1 min: <b>min</b></li><li>every 2 min: <b>odd</b></li></ul>"* && "$out" != *never* ]]'
check "CA2 quiet slots merge into one row; a job fires once in its slot at its time (#508)" '[[ "$out" == *"<p class=\"none\">quiet 13:45 - 14:00</p><h2>14:00</h2><ul class=\"sj\"><li><b>hr</b> 14:00</li><li><b>once</b> 14:03</li></ul><p class=\"none\">quiet 14:05 - 14:45</p>"* ]]'
out5=$(sc 5m 0)
check "CA3 5m view: 1 min slots, 1-min job expanded in rows, odd job every 2nd row (#508)" '[[ "$out5" == *"quiet 13:46 - 13:47</p><h2>13:47</h2><ul class=\"sj\"><li><b>min</b> 13:47</li><li><b>odd</b> 13:47</li></ul><h2>13:48</h2><ul class=\"sj\"><li><b>min</b> 13:48</li></ul>"* && "$out5" != *"sj rep"* ]]'
check "CA4 prev/now/next links carry the window start as from= (#508)" '[[ "$out5" == *"<a href=\"schedule?view=5m&amp;from=999660\">&lt; earlier</a> <a href=\"schedule?view=5m\">now</a> <a href=\"schedule?view=5m&amp;from=1000260\">later &gt;</a>"* ]]'
check "CA5 from= opens the window there, rounded down to the slot (#508)" 'out=$(sc 24h 1086400); [[ "$out" == "<p>Tue 13 Jan 13:00 - Wed 14 Jan 13:00."* ]]'
check "CA6 page: default 1h, view bar links, bad view falls back (#508)" 'grep -q "<a href=\"schedule?view=1h\" aria-current=\"page\">1h</a>" "$T/sched_cal" && P=$(curl -s "$U/schedule?view=%3Cx&from=1"); [[ "$P" == *"aria-current=\"page\">1h<"* && "$P" != *"<x"* ]] && grep -q "aria-current=\"page\">list<" "$T/sched"'
check "CA9 bad from= (abc, -1, empty, 1e30, tag) never fails, never echoed (#508)" '(for f in abc -1 "" 1e30 %3Cscript%3E 99999999999999999999999; do c=$(curl -s -o "$T/bf" -w "%{http_code}" "$U/schedule?view=6h&from=$f"); [ "$c" = 200 ] && grep -q "<h2>\|class=\"none\"" "$T/bf" && ! grep -q "<script>" "$T/bf" || { echo "bad: $f $c"; exit 1; }; done)'
check "CA10 huge from= is clamped to year 2100, no later link (#508)" 'P=$(curl -s "$U/schedule?view=1h&from=99999999999999"); [[ "$P" != *"later"* && ( "$P" == *"<p>Fri 01 Jan "* || "$P" == *"<p>Thu 31 Dec "* ) ]]'
check "CA10b from=100: earlier link never goes below 0 (#508)" 'P=$(curl -s "$U/schedule?view=1h&from=100"); [[ "$P" == *"&lt; earlier"* && "$P" != *"from=-"* ]]'
check "CA11 old ?v=6h&p=1 link still works: 6h view, an earlier link (#508)" 'P=$(curl -s "$U/schedule?v=6h&p=1"); [[ "$P" == *"aria-current=\"page\">6h<"* && "$P" == *"&lt; earlier"* ]] && P0=$(curl -s "$U/schedule?v=6h&p=0") && [[ "$P0" == *"aria-current=\"page\">6h<"* ]]'
# #508: slot math with real zones. Each view's window must tile: the next
# window starts where this one ends, prev(next(x)) = x, edges rise, across DST.
sd() { TZ=$1 STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys, time; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
time.tzset(); bad=[]
for tz_t in map(int, sys.argv[2:]):
  for v,(unit,step,n) in m.SCHED_VIEWS.items():
    s=m.sched_floor(v,tz_t); e=m.sched_slots(v,tz_t)
    nx=m.sched_slots(v,e[-1]); pv=m.sched_slots(v,s,-1)
    if len(e)!=n+1 or any(b<=a for a,b in zip(e,e[1:])): bad.append((v,'edges'))
    if m.sched_floor(v,s)!=s or e[0]!=s: bad.append((v,'floor'))
    if nx[0]!=e[-1] or m.sched_slots(v,pv[0])[-1]!=s or pv[-1]!=s: bad.append((v,'tile'))
    if m.sched_slots(v,pv[0],1)[0]!=s: bad.append((v,'prevnext'))
    if unit in ('day','month','year') and any(time.localtime(x).tm_hour for x in e): bad.append((v,'midnight'))
    if unit=='hour' and any(time.localtime(x).tm_hour%step or time.localtime(x).tm_min for x in e): bad.append((v,'grid'))
print(bad or 'ok')" "$S" "${@:2}" 2>&1; }
check "CA12 spring-forward 2027-03-14 (US): every view tiles, prev/next round-trip (#508)" '[ "$(sd America/Chicago 1805000000 1805004000 1805040000 1805090000)" = ok ]'
check "CA13 fall-back 2027-11-07 (US): every view tiles, prev/next round-trip (#508)" '[ "$(sd America/Chicago 1825500000 1825540000 1825560000 1825590000)" = ok ]'
check "CA14 half-hour zone and UTC tile too (#508)" '[ "$(sd Asia/Kolkata 1805000000 1825540000)" = ok ] && [ "$(sd UTC 0 1000000)" = ok ]'
check "CA15 24h view across spring-forward: 24 real hours, local labels skip 02:00 (#508)" 'TZ=America/Chicago STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys, time; sp=u.spec_from_file_location(\"m\", sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m); time.tzset()
e=m.sched_slots(\"24h\",1805000000); h=[time.strftime(\"%H\",time.localtime(x)) for x in e[:-1]]
print(e[-1]-e[0], \"02\" in h, h.count(\"03\"))" "$S" | grep -q "^86400 False 1$"'
# #515: grid views. Cells must tile the window, every cell link must open
# a rows window that STARTS at the cell, and earlier/later must round-trip,
# on the US DST dates and in UTC.
gd() { TZ=$1 STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys, time, re; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
time.tzset(); bad=[]
d={'jobs':[dict(job='w',scope='user',secs=604800,next=1805000000*10**6,failed=False)]}
want={'week':168,'month':None,'year':12}
for t in map(int, sys.argv[2:]):
  for v in ('week','month','year'):
    h=m.sched_grid(d,v,t,0)
    e=m.sched_slots(v,t)
    links=re.findall(r'href=\"schedule\?view=(\w+)&amp;from=(\d+)\"',h)
    cells=[(w,int(f)) for w,f in links if w not in (v,)]
    lo,hi=e[0],e[-1]
    # tile: cell starts rise, all inside the window, each is a window start of its target view
    if len(cells)!=len(set(cells)): bad.append((v,'dup'))
    if any(not lo<=f<hi for _,f in cells): bad.append((v,'outside'))
    if any(m.sched_floor(w,f)!=f for w,f in cells): bad.append((v,'notstart'))
    exp={'week':'1h','month':'24h','year':'month'}[v]
    if {w for w,_ in cells}!={exp}: bad.append((v,'target'))
    n=len(cells)
    if v=='week' and n not in (167,168): bad.append((v,'n',n))
    if v=='year' and n!=12: bad.append((v,'n',n))
    if v=='month':
      days=round((hi-lo)/86400)
      if n!=days: bad.append((v,'n',n,days))
    # day cells are real local days; hour cells tile each day
    if v=='week':
      for a,b in zip(e,e[1:]):
        c=m.sched_hour_cells(a,b); ks=sorted(c.values())
        if ks[0][0]!=a or ks[-1][1]!=b or any(x[1]!=y[0] for x,y in zip(ks,ks[1:])): bad.append((v,'daytile',a))
    # round trip through the page's own links
    nxt=int(re.search(r'from=(\d+)\">later',h).group(1)); prv=int(re.search(r'from=(\d+)\">&lt; earlier',h).group(1))
    if nxt!=hi or m.sched_slots(v,nxt)[0]!=hi or m.sched_slots(v,prv)[-1]!=lo: bad.append((v,'nav'))
    if re.search(r'from=(\d+)\">later',m.sched_grid(d,v,nxt,0)) is None: bad.append((v,'nonext'))
    back=re.search(r'from=(\d+)\">&lt; earlier',m.sched_grid(d,v,nxt,0))
    if int(back.group(1))!=lo: bad.append((v,'roundtrip'))
print(bad or 'ok')" "$S" "${@:2}" 2>&1; }
check "CA20 grids tile + cell links open the right rows window + prev/next round-trip, spring-forward 2027-03-14 (#515)" '[ "$(gd America/Chicago 1805000000 1805040000 1805090000 1800000000)" = ok ]'
check "CA21 same, fall-back 2027-11-07 (#515)" '[ "$(gd America/Chicago 1825500000 1825560000 1825590000 1827000000)" = ok ]'
check "CA22 same in UTC and a half-hour zone (#515)" '[ "$(gd UTC 1000000000 1805000000)" = ok ] && [ "$(gd Asia/Kolkata 1805000000 1825540000)" = ok ]'
dstc() { TZ=America/Chicago STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys, time; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m); time.tzset()
for ds in ((2027,3,14),(2027,11,7)):
  a=int(time.mktime(ds+(0,0,0,0,0,-1))); b=int(time.mktime((ds[0],ds[1],ds[2]+1,0,0,0,0,0,-1))); c=m.sched_hour_cells(a,b)
  print(len(c), (b-a)//3600, sorted(c)[:4], c.get(1), 2 in c)" "$S" 2>&1; }
check "CA23 DST day hour cells: spring has no 02, fall has a 2 h cell for 01 (#515)" 'o=$(dstc); [[ "$o" == *"23 23 [0, 1, 3, 4] "*"False"*"24 25 [0, 1, 2, 3] "*"True"* ]] && [[ "$o" == *"False"*"(1"* ]] || { echo "$o"; false; }'
gj() { TZ=UTC STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
j=lambda n,s,f=False: dict(job=n,scope='user',secs=s,next=1000020*10**6,failed=f)
d={'jobs':[j('wk',604800),j('bad',604800,True),j('hourly',3600),j('off',604800)]}
d['jobs'][3].pop('next')
print(m.sched_grid(d, sys.argv[2], 1767225600, 0))" "$S" "$@" 2>&1; }
out=$(gj week)
check "CA24 week grid: strip holds hourly, cell counts wk+bad, '!' on failed, no unscheduled, 44px css (#515)" '[[ "$out" == *"every 1 h: <b>hourly</b>"* && "$out" == *"<td class=\"bad\"><a href=\"schedule?view=1h&amp;from=1767618000\" aria-label=\"Mon 05 Jan 13:00: 2 runs, a job FAILED\">2!</a></td>"* && "$out" == *"class=\"z\"><a href=\"schedule?view=1h&amp;from=1767621600\" aria-label=\"Mon 05 Jan 14:00: 0 runs\">-</a>"* && "$out" != *"<b>off"* ]] && grep -q "\.grid td a{display:block;min-height:44px" "$S"'
out=$(gj month)
check "CA25 month grid: Monday-first, blank pad cells, day cell links to that day in the 24h view (#515)" '[[ "$out" == *"<th>Mon</th><th>Tue</th>"* && "$out" == *"<tr><td></td><td></td><td></td><td class=\"z\"><a href=\"schedule?view=24h&amp;from=1767225600\""* && "$out" == *"<td class=\"bad\"><a href=\"schedule?view=24h&amp;from=1767571200\" aria-label=\"Mon 05 Jan: 2 runs, a job FAILED\">05<br>2!"* && "$out" == *"January 2026"* ]]'
out=$(gj year)
check "CA26 year grid: 12 month cells, 3 per row, each links to its month view (#515)" '[ "$(grep -o "<td" <<<"$out" | wc -l)" = 12 ] && [ "$(grep -o "<tr>" <<<"$out" | wc -l)" = 4 ] && [[ "$out" == *"<a href=\"schedule?view=month&amp;from=1767225600\" aria-label=\"January 2026"* ]]'
check "CA27 page serves each grid view, view bar marks it, zoom link works (#515)" '(for v in week month year; do P=$(curl -s "$U/schedule?view=$v"); [[ "$P" == *"aria-current=\"page\">$v<"* && "$P" == *"<table class=\"grid"* && "$P" == *"later &gt;"* ]] || { echo "bad $v"; exit 1; }; done)'
hot() { TZ=UTC STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
j=lambda n,f=False,s='user': dict(job=n,scope=s,secs=3600,next=1000020*10**6,failed=f)
d={'jobs':[j('a'),j('b'),j('c'),j('d'),j('e'),j('f',True,'system')]}
print(m.sched_calendar(d, sys.argv[2], None, 1000000))" "$S" "$@" 2>&1; }
out=$(hot 6h)
check "CA16 +N more: 3 chips, then a tap target to the finer view at that slot (#508)" '[[ "$out" == *"<li><b>c</b> 13:47</li><li class=\"more\"><a href=\"schedule?view=1h&amp;from=999900\">+3 more</a></li>"* && "$out" != *"<b>d</b>"* ]]'
out=$(hot 5m)
check "CA17 +N more in the finest view is plain text (#508)" '[[ "$out" == *"<li class=\"more\">+3 more</li>"* && "$out" != *"+3 more</a>"* ]]'
out=$(TZ=UTC STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
j=lambda n,s,f: dict(job=n,scope='user',secs=s,next=1000020*10**6,failed=f)
print(m.sched_calendar({'jobs':[j('slow',900,True),j('fast',60,True)]}, '1h', None, 1000000))" "$S" 2>&1)
check "CA18 failed run: red class AND the word FAILED, in rows and in the repeats strip (#508)" '[[ "$out" == *"<li class=bad><b>slow</b> FAILED 13:47</li>"* && "$out" == *"<li class=bad>every 1 min: <b>fast</b> FAILED</li>"* ]]'
# #237 step 1: expanded runs. Runs 1000080..1000800 skip minutes: the list
# is exact, the old next+period projection is not. Past 1004000 it projects.
sr() { TZ=UTC STATE_DIR=$T/st python3 -I -c "
import importlib.util as u, sys; sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
r=[1000020,1000080,1000800,1003600,1004500]
j=dict(job='exact',scope='user',secs=60,next=1000020*10**6,failed=False,runs=r,complete_until=1004000,approx=False,jitter=0)
print(m.sched_hits(j,1000000,1000200), m.sched_hits(j,1000000,1005000), m.sched_hits(j,1000100,1000200))
print(m.sched_calendar({'jobs':[dict(j,approx=True)]}, '5m', None, 1000000))" "$S" 2>&1; }
check "CA7 expanded runs: counted from the list, tail projected past complete_until (#237)" 'out=$(sr); [[ "$out" == "(2, 1000020) (20, 1000020) (0, 0)"* ]] || { echo "$out"; false; }'
check "CA8 drifting jobs get a ~ text cue; runs from the list (#237)" 'out=$(sr); [[ "$out" == *"<li><b>exact</b> 13:47 ~</li>"* && "$out" == *"<p class=\"none\">quiet 13:49 - 13:51</p>"* ]]'
check "SC6 ? menu has Schedule, not on its own page (#193)" 'curl -s $U/help.js | grep -q "sc=mk(\"button\",\"hsched\");.*<span>Schedule</span>" && curl -s $U/help.js | grep -q "if(!B.classList.contains(\"sched\"))menu.appendChild(sc)"'
check "SC7 ? menu has Activity log + live view, not on own page (#241)" 'curl -s $U/help.js | grep -q "ac=mk(\"button\",\"hact\"),lv=mk(\"button\",\"hlive\")" && curl -s $U/help.js | grep -q "if(!/\\\\/activity\$/.test(LP))menu.appendChild(ac);if(!/\\\\/live\$/.test(LP))menu.appendChild(lv)" && curl -s $U/help.js | grep -q "ac.onclick=function(){location.href=\"activity\"};lv.onclick=function(){location.href=\"live\"}"'
# #132: what each Claude is doing, under the search bar
mkdir -p "$T/st/status" "$T/st2"; now=$(date +%s)
printf '{"name":"claude","time":%s,"text":"Running   tests"}' "$now" > "$T/st/status/claude.json"
printf '{"name":"claude2","time":%s,"text":"x"}' $((now-3600)) > "$T/st2/claude2.json"
echo 'not json' > "$T/st/status/bad.json"; echo '{"name":"q"}' > "$T/st2/half.json"
idle=$(date -d @$((now-3600)) +%H:%M)
check "CS1 status: fresh line, idle line from extra dir, bad files skipped (#132)" '[ "$(curl -s $U/api/status | python3 -c "import json,sys; print(json.dumps(json.load(sys.stdin)[\"lines\"]))")" = "[\"claude: Running tests\", \"claude2: idle since $idle\"]" ]'
check "CS2 status line under the search bar, text only, on the usage timer (#132)" 'P=$(curl -s $U/); J=$(curl -s $U/app.js); [[ "$P" == *"</div><div id=\"cstat\"></div><div id=\"ubar\"><button id=\"recent\" "*"</svg><span class=\"ulb\">Recent</span></button><button id=\"upd\" "*"</button><button id=\"unread\" role=\"switch\" aria-checked=\"false\">Unread only</button></div><p id=\"unone\" hidden>Nothing unread</p><div id=\"recv\" hidden><ul id=\"recl\"></ul><p id=\"rend\"></p></div><div id=\"updv\" hidden><button id=\"gsubtn\" type=\"button\" hidden>Review gsu plan</button><button id=\"vfbtn\" type=\"button\" hidden>Review Verify cards</button><div id=\"updl\"></div><p id=\"uend\"></p></div><div id=\"utoast\" role=\"status\" hidden><span id=\"utxt\"></span><button id=\"uundo\" type=\"button\">Undo</button></div><section id=\"schedsec\" aria-label=\"Scheduled tasks\"><h2>Scheduled tasks</h2><ul id=\"schedl\"></ul><p id=\"schedf\" hidden></p><p id=\"schede\">No scheduled task has run yet</p></section><ul id=\"nowl\" hidden></ul><ul id=\"pins\" hidden></ul><ul id=\"list\">"* && "$J" == *"S=\$(\"cstat\");"* && "$J" == *"function usage(){cstat();"* ]]'
printf '{"time":%s,"task":"#138  Investigating SSH"}' "$now" > "$T/st/status/claude.task"
printf '{"time":%s,"task":"#9 old"}' "$now" > "$T/st2/claude2.task"
check "CS4 task line first, step under it; idle hides task (#132)" '[ "$(curl -s $U/api/status | python3 -c "import json,sys; print(json.dumps(json.load(sys.stdin)[\"lines\"]))")" = "[\"claude: #138 Investigating SSH\", \"  - Running tests\", \"claude2: idle since $idle\"]" ]'
# #2796: effort level in the block, from NAME.effort
ej() { curl -s $U/api/status | python3 -c "import json,sys; print(json.dumps({b['name']:b.get('effort') for b in json.load(sys.stdin)['blocks']},sort_keys=True))"; }
printf '{"time":%s,"level":"high"}' "$now" > "$T/st/status/claude.effort"
printf '{"time":%s,"level":"default"}' "$now" > "$T/st2/claude2.effort"
printf '{"time":%s,"level":"x y; rm"}' "$now" > "$T/st/status/bad.effort"
out=$(ej)
check "CS-E1 block has its level; missing file: no key; junk level dropped (#2796)" '[ "$out" = "{\"claude\": \"high\", \"claude2\": \"default\"}" ]'
rm "$T/st/status/claude.effort"; out=$(ej)
check "CS-E2 no effort file: no level (#2796)" '[ "$out" = "{\"claude\": null, \"claude2\": \"default\"}" ]'
check "CS-E3 page adds only the level after the name (#2796)" 'curl -s $U/app.js | grep -qF "if(b.effort)nm+=\" \"+b.effort"'
# #441: a task line naming a card outside Now shows its column
echo "#9 [Now] in now" >> "$T/st/board-snapshot.txt"
printf '#77 [Verify] shipped\n' > "$T/st/reception-board.txt"
tl() { printf '{"time":%s,"task":"%s"}' "$now" "$1" > "$T/st/status/claude.task"; curl -s $U/api/status | python3 -c "import json,sys; print(json.load(sys.stdin)['lines'][0])"; }
out=$(tl "#77 check dry run")
check "CS9 Verify card in task line shows (Verify) (#441)" '[ "$out" = "claude: #77 (Verify): check dry run" ]'
out=$(tl "#2 waiting")
check "CS10 Waiting card shows its column (#441)" '[ "$out" = "claude: #2 (Waiting on user): waiting" ]'
out=$(tl "#9 now card")
check "CS11 Now card unchanged (#441)" '[ "$out" = "claude: #9 now card" ]'
out=$(tl "#555 not on board")
check "CS12 unknown card unchanged (#441)" '[ "$out" = "claude: #555 not on board" ]'
# #463: a worker (not the manager, CLAUDE_STATUS_NAME=claude) whose card left Now is idle
printf '{"name":"claude3","time":%s,"text":"Opening the PR"}' "$now" > "$T/st/status/claude3.json"
# shellcheck disable=SC2317,SC2329  # called inside check strings
w3() { printf '{"time":%s,"task":"%s"}' "$now" "$1" > "$T/st/status/claude3.task"; curl -s -o /dev/null $U/api/list; curl -s $U/api/status | python3 -c "import json,sys; d=json.load(sys.stdin); b=[x for x in d['blocks'] if x['name']=='claude3'][0]; print(b['task'], '|', b['step'], '|', bool(b['idle']), '|', [x for x in d['lines'] if x.startswith('claude3')][0][:19])"; }
out=$(w3 "#77 Opening the PR")
check "CS13 worker card in Verify -> idle, no task (#463)" '[ "$out" = " |  | True | claude3: idle since" ]'
echo "#1 [Now] old next" >> "$T/st/board-snapshot.txt"
out=$(w3 "#1 Writing tests")
check "CS14 worker card in Now, open issue -> shown (#463)" '[ "$out" = "#1 Writing tests | Opening the PR | False | claude3: #1 Writing" ]'
sed -i '/^#1 \[Now\]/d' "$T/st/board-snapshot.txt"
out=$(w3 "#9 Writing tests")
check "CS14b worker card in Now but not an open issue (no Now card on the page) -> idle (#463)" '[ "$out" = " |  | True | claude3: idle since" ]'
out=$(w3 "#555 not on board")
check "CS15 worker card not on board, not an open issue -> idle (#463)" '[ "$out" = " |  | True | claude3: idle since" ]'
out=$(w3 "#3 fixing")
check "CS15b worker task names a PR (no Now card) -> idle (#463)" '[ "$out" = " |  | True | claude3: idle since" ]'
# #1303: a running route beats a task line naming a card in review
rt() { printf '{"time":%s,"workers":{"claude3":{"state":"busy"}},"routes":[%s]}' "$now" "$1" >"$T/st/router-heartbeat.json"; w3 "#77 Opening the PR"; }
out=$(rt '{"card":5,"worker":"claude3","state":"running"}')
check "CS15u running route on #5, task line in Verify -> busy on #5 (#1303)" '[ "$out" = "#5 running | Opening the PR | False | claude3: #5 running" ]'
out=$(rt '{"card":77,"worker":"claude3","state":"review"}')
check "CS15v review route only -> still idle (#463 kept, #1303)" '[ "$out" = " |  | True | claude3: idle since" ]'
rm -f "$T/st/router-heartbeat.json"
# #555: router heartbeat says p0-standby -> the idle line says so
hbw() { printf '{"time":%s,"workers":{"claude3":{"state":"%s"}}}' "$1" "$2" >"$T/st/router-heartbeat.json"; curl -s $U/api/status | python3 -c "import json,sys; d=json.load(sys.stdin); print([x for x in d['lines'] if x.startswith('claude3')][0], [x['standby'] for x in d['blocks'] if x['name']=='claude3'][0])"; }
out=$(hbw "$now" p0-standby)
check "CS15p p0-standby in the heartbeat: idle line says P0 standby (#555)" '[[ $out == "claude3: P0 standby, idle since "*" True" ]]'
out=$(hbw "$now" no-cards)
check "CS15q other verdict: plain idle line (#555)" '[[ $out == "claude3: idle since "*" False" ]]'
out=$(hbw "$((now - 900))" p0-standby)
check "CS15r stale heartbeat (15 min): plain idle line (#555)" '[[ $out == "claude3: idle since "*" False" ]]'
# #614: a worker in the heartbeat with no status file still gets a row
printf '{"time":%s,"workers":{"claude3":{"state":"limits"},"claude9":{"state":"limits"}}}' "$now" >"$T/st/router-heartbeat.json"
out=$(curl -s $U/api/status | python3 -c "import json,sys; d=json.load(sys.stdin); print(*[x for x in d['lines'] if x.startswith('claude9')])")
check "CS15s heartbeat worker without a status file: idle row, not vanished (#614)" '[ "$out" = "claude9: idle since ?" ]'
# #717: a remote worker's status saved by the router shows its time
mkdir -p "$T/st/remote-status"
printf '{"name":"claude9","time":%s,"text":"x"}' "$((now - 3600))" >"$T/st/remote-status/claude9.json"
out=$(curl -s $U/api/status | python3 -c "import json,sys; d=json.load(sys.stdin); print(*[x for x in d['lines'] if x.startswith('claude9')])")
check "CS15s2 remote-status file: real idle time, not ? (#717)" '[[ $out == "claude9: idle since "[0-9][0-9]:[0-9][0-9] ]]'
rm -rf "$T/st/remote-status"
printf 'garbage' >"$T/st/router-heartbeat.json"
out=$(curl -s $U/api/status | python3 -c "import json,sys; d=json.load(sys.stdin); print(len(d['blocks']))")
check "CS15t unreadable heartbeat: page still works, no extra rows (#614)" '[ "$out" -ge 1 ]'
rm -f "$T/st/router-heartbeat.json"
sed -i '/^#4 \[Next\]/d' "$T/st/board-snapshot.txt"
out=$(w3 "#4 off the board")
check "CS15c worker card off the board but an open issue -> shown (#463)" '[ "$out" = "#4 off the board | Opening the PR | False | claude3: #4 off the" ]'
echo "#4 [Next] P0 next" >> "$T/st/board-snapshot.txt"
out=$(tl "#77 check dry run")
check "CS16 manager card in Verify still shown with (Verify) (#463, #441)" '[ "$out" = "claude: #77 (Verify): check dry run" ]'
rm -f "$T/st/status/claude3."*
sed -i '/^#9 \[Now\]/d' "$T/st/board-snapshot.txt"; rm -f "$T/st/reception-board.txt"
printf '{"time":%s,"task":"#138  Investigating SSH"}' "$now" > "$T/st/status/claude.task"
