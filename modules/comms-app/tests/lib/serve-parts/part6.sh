# shellcheck shell=bash
# Part 6 of test_serve_comms_app.sh, sourced by it (#1048): one
# file of 1900 lines made shellcheck use 400+ MB. Same shell, same
# variables; shellcheck sees each part alone, so SC2154 is off.
# shellcheck disable=SC2016,SC2034,SC2086,SC2154,SC2317,SC2329
# #641 fix: the 3 s polls after Stop all / Resume / row stop force a
# redraw only while their button is busy; forcing it for 2 min wiped
# other buttons (Wake "Failed (429), retry").
check "WK8 stop polls force redraw only while busy" 'echo "$J" | grep -q "if(document.querySelector(\"#stopbar button.busy\"))CSK=\"\";cstat()" && echo "$J" | grep -q "if(document.querySelector(\".rsb.busy\"))CSK=\"\";cstat()" && ! echo "$J" | grep -q "{CSK=\"\";cstat();if(++"'
# #826: button -> text. claude2 was woken in WK3; fake router ticks say what happened.
HBW=$T/st/router-heartbeat.json; n2=$(date +%s)
wkt() { curl -s $U/api/status | python3 -c "import json,sys;print({x['name']:x for x in json.load(sys.stdin)['blocks']}['claude2']['wake'])"; }
rm -f "$HBW"; o1=$(wkt)
printf '{"time":%s,"workers":{"claude2":{"state":"no-cards"}},"routes":[],"starved":[]}' "$n2" > "$HBW"; o2=$(wkt)
check "WK9 after the tap: waiting text, then the router's answer (no card)" '[ "$o1" = "Wake sent, waiting for the router" ] && [ "$o2" = "no worker-ok card for claude2" ]'
check "WK10 UI: result text replaces the button; success redraws at once" '[[ "$J" == *"b.wake?el(\"span\",\"wkr\",b.wake):wakeb(b.name)"* && "$J" == *"set(\"Wake sent\",true);CSK=\"\";cstat()"* ]]'
rm -r "$T/st/status" "$T/st2" "$WR"
# #220 link summaries: token, http(s) only, label, log, cap, UI
lk() { curl -s -w ' %{http_code}' -H 'Content-Type: application/json' -d "$1" "$U/api/lookup"; }
R0=$(wc -l < "$T/st/receptionist-chats.jsonl" 2>/dev/null || echo 0)
out=$(lk '{"url":"https://example.com/a"}')
check "LK1 api/lookup without token: 403, summarizer not run" '[ "${out##* }" = 403 ] && [ ! -e "$T_LK" ]'
out=$(lk "{\"token\":\"$TOK\",\"url\":\"file:///etc/passwd\"}")
check "LK2 non-http(s) link: 400, summarizer not run" '[ "${out##* }" = 400 ] && [ ! -e "$T_LK" ]'
out=$(lk "{\"token\":\"$TOK\",\"url\":\"https://example.com/a\"}")
check "LK3 good link: 200, labelled unverified, summary only (no envelope), log 600 + web" '[ "${out##* }" = 200 ] && [[ "$out" == *unverified* && "$out" == *"line one"* && "$out" != *untrusted-data* ]] && [ "$(stat -c %a "$T/st/receptionist-lookups.jsonl")" = 600 ] && grep -q "\"web\": true" "$T/st/receptionist-lookups.jsonl"'
lk "{\"token\":\"$TOK\",\"url\":\"https://example.com/b\"}" >/dev/null
out=$(lk "{\"token\":\"$TOK\",\"url\":\"https://example.com/c\"}")
check "LK4 daily cap (2): third call 429, summarizer ran twice" '[ "${out##* }" = 429 ] && [ "$(wc -l < "$T_LK")" = 2 ]'
J=$(curl -s $U/app.js); CJ=$(curl -s $U/chat.js)
check "LK5 both pages: data-sum=1, menu code in app.js and chat.js" '[[ "$(curl -s "$U/")" == *"data-sum=\"1\""* && "$(curl -s "$U/chat")" == *"data-sum=\"1\""* && "$J" == *"linkmenu(a,m[0])"* && "$CJ" == *"linkmenu(a,m[0])"* && "$J" == *"function lookup(a,u,again)"* ]]'
check "LK6 receptionist chat log untouched by lookups" '[ "$(wc -l < "$T/st/receptionist-chats.jsonl" 2>/dev/null || echo 0)" = "$R0" ]'
# #1289: saved link summaries (hit, again, failure, mode, cap of entries)
n0=$(wc -l < "$T_LK"); l0=$(wc -l < "$T/st/receptionist-lookups.jsonl")
out=$(lk "{\"token\":\"$TOK\",\"url\":\"https://example.com/a\"}")
check "LS1 saved link at the daily cap: 200 cached with date, stub not run, cap not used" '[ "${out##* }" = 200 ] && [[ "$out" == *"\"cached\": true"* && "$out" == *"\"at\": \"20"* ]] && [ "$(wc -l < "$T_LK")" = "$n0" ] && [ "$(wc -l < "$T/st/receptionist-lookups.jsonl")" = "$l0" ]'
check "LS2 store file mode 600; Summarize again past the cap is refused, entry kept" '[ "$(stat -c %a "$T/st/link-summaries.json")" = 600 ] && [ "$(lk "{\"token\":\"$TOK\",\"url\":\"https://example.com/a\",\"again\":true}" | tail -c 4 | tr -d " ")" = 429 ] && grep -q "line one" "$T/st/link-summaries.json"'
out=$(LOOKUP_DAILY_MAX=9 STATE_DIR=$T/st3 LOOKUP_BIN=$T/lookup python3 -I -c "
import importlib.util as u, sys, os, stat, json
sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
os.makedirs(m.STATE, exist_ok=True)
n=lambda: len(open(os.environ['T_LK']).read().split())
b=n(); c,r=m.lookup('https://example.com/z'); assert c==200 and not r['cached'] and n()==b+1
c,r=m.lookup('https://example.com/z'); assert r['cached'] and n()==b+1
d=m.link_sums_load(); d['https://example.com/z']['answer']='OLD'; m.link_sums_save('https://example.com/z', d['https://example.com/z'])
c,r=m.lookup('https://example.com/z', True); assert not r['cached'] and n()==b+2 and r['answer']!='OLD'
assert m.link_sums_load()['https://example.com/z']['answer']==r['answer']
open(os.environ['T_LK'],'a').close(); os.environ['LOOKUP_BIN']='/nonexistent'; m.LOOKUP_BIN='/nonexistent'
c,r=m.lookup('https://example.com/fail'); assert c!=200 and 'https://example.com/fail' not in m.link_sums_load()
m.LINK_SUMS_MAX=3; os.remove(m.link_sums_path())
for i in range(5): m.link_sums_save('u%d'%i, {'answer':'x','at':'2026-01-0%d'%(i+1)})
assert sorted(m.link_sums_load())==['u2','u3','u4'], m.link_sums_load()
assert stat.S_IMODE(os.stat(m.link_sums_path()).st_mode)==0o600
print('ok')" "$S" 2>&1)
check "LS3 again replaces entry and reruns stub; failure not saved; 3-entry cap drops oldest; 0600" '[ "${out##*$'"'"'\n'"'"'}" = ok ]'
# #3372: retry a failed run once; free the slot; 3 at once
cat > "$T/flaky" <<'L'
#!/bin/sh
n=$(cat "$T_FLAKY" 2>/dev/null || echo 0)
echo $((n+1)) > "$T_FLAKY"
[ "$n" -lt "$FLAKY_FAILS" ] && { echo boom >&2; exit 1; }
[ -n "$SLOW" ] && sleep 2
exec "$T/lookup" "$@"
L
chmod +x "$T/flaky"
export T T_FLAKY=$T/fl FLAKY_FAILS=1
out=$(LOOKUP_DAILY_MAX=99 STATE_DIR=$T/st4 LOOKUP_BIN=$T/flaky python3 -I -c "
import importlib.util as u, sys, os, threading
sp=u.spec_from_file_location('m', sys.argv[1]); m=u.module_from_spec(sp); sp.loader.exec_module(m)
os.makedirs(m.STATE, exist_ok=True)
runs=lambda: int(open(os.environ['T_FLAKY']).read())
c,r=m.lookup('https://example.com/r1'); assert c==200 and runs()==2, (c,r,runs())
open(os.environ['T_FLAKY'],'w').write('0'); os.environ['FLAKY_FAILS']='2'
c,r=m.lookup('https://example.com/r2'); assert c==502 and runs()==2, (c,runs())
c,r=m.lookup('https://example.com/r2'); assert c==200, (c,r)
os.environ['SLOW']='1'; os.environ['FLAKY_FAILS']='0'
res=[]
def go(i): res.append(m.lookup('https://example.com/p%d'%i)[0])
ts=[threading.Thread(target=go,args=(i,)) for i in range(3)]
[t.start() for t in ts]
import time; time.sleep(0.8)
c4,_=m.lookup('https://example.com/p9')
[t.join() for t in ts]
assert c4==429 and res==[200]*3, (c4,res)
print('ok')" "$S" 2>&1)
check "LP1 failed run retried once; 2 fails -> 502, later tap runs; 3 parallel answer, 4th 429" '[ "${out##*$'"'"'\n'"'"'}" = ok ]'
# #3442: pages carry LOOKUP_PARALLEL; lookup() turns a tap away only at that many running
LPP=$(free_port); LOOKUP_PARALLEL=2 PORT=$LPP python3 -I "$S" > "$T/log-lp" 2>&1 & LPPID=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null http://127.0.0.1:$LPP/ && break; sleep 0.3; done
LP2P=$(curl -s http://127.0.0.1:$LPP/); LP2C=$(curl -s http://127.0.0.1:$LPP/chat); LP2J=$(curl -s http://127.0.0.1:$LPP/app.js); kill $LPPID
check "LP2 app and chat pages carry LOOKUP_PARALLEL (2); lookup() blocks only at that many running, no single LK flag (#3442)" '[[ "$LP2P" == *"data-par=\"2\""* && "$LP2C" == *"data-par=\"2\""* && "$LP2J" == *"if(LK>=(+document.body.dataset.par||1))"* && "$LP2J" == *"LK++;"* && "$LP2J" == *"LK--;"* && "$LP2J" != *"if(LK){"* && "$LP2J" != *"LK=1;"* ]]'
J=$(curl -s $U/app.js)
check "LS4 UI: Saved date + 44px Summarize again button posting again:true" '[[ "$J" == *"Summarize again"* && "$J" == *"again:!!again"* && "$J" == *"Saved "* ]]&& grep -q "lkagain{min-height:44px" "$S"'
# #243: pictures in the chat
pj() { python3 -c "
import base64,json,sys
n,sz,tok=int(sys.argv[1]),int(sys.argv[2]),sys.argv[3]
b=base64.b64encode(b'\x89PNG\r\n\x1a\n'+b'x'*(sz-8)).decode()
print(json.dumps({'text':sys.argv[4],'pngs':[b]*n,'token':tok}))" "$@"; }
chp() { pj "$@" | curl -s -w '\n%{http_code}' -H 'Content-Type: application/json' -d @- $U/api/chat; }
CP=$T/st/chat-pics; rm -f "$CL_ARGS"
out=$(chp 2 5000 wrong hi)
check "CP1 pictures, wrong token: 403, no file, Claude not run" '[ "${out##*$'"'"'\n'"'"'}" = 403 ] && [ ! -e "$CL_ARGS" ] && [ ! -e "$CP" ]'
out=$(chp 5 950000 "$TOK" "look")
check "CP2 5 pictures of 950 KB: 200; prompt has their absolute paths; max-turns 6+5" 'python3 -c "import json,sys; a=json.load(open(sys.argv[1]))[\"argv\"]; p=a[a.index(\"-p\")+1]; assert p.count(sys.argv[2]+\"/pics/chat-\")==5 and \"attached 5 picture(s)\" in p and a[a.index(\"--max-turns\")+1]==\"11\"" "$CL_ARGS" "$T/rec" && [ "${out##*$'"'"'\n'"'"'}" = 200 ]'
check "CP3 stored 0600 in a 0700 folder; per-turn copy removed after the turn" '[ "$(stat -c %a "$CP")" = 700 ] && [ "$(ls $CP | wc -l)" = 5 ] && [ "$(stat -c %a $CP/* | sort -u)" = 600 ] && [ ! -e "$T/rec/pics" ]'
check "CP4 log has pic names, no base64" 'python3 -c "import json,sys; d=json.loads(open(sys.argv[1]).readlines()[-1]); assert len(d[\"pics\"])==5 and all(x.startswith(\"chat-\") for x in d[\"pics\"]) and len(json.dumps(d))<2000" "$T/st/receptionist-chats.jsonl"'
out=$(chp 1 1000001 "$TOK" "big")
check "CP5 one byte over 1 MB: 413" '[ "${out##*$'"'"'\n'"'"'}" = 413 ]'
out=$(chp 6 5000 "$TOK" "six")
check "CP6 6 pictures: 400" '[ "${out##*$'"'"'\n'"'"'}" = 400 ] && [[ "$out" == *"max 5"* ]]'
out=$(pj 1 100 "$TOK" "x" | sed 's/"pngs": \["/"pngs": ["AAAA/' | curl -s -w '\n%{http_code}' -H 'Content-Type: application/json' -d @- $U/api/chat)
check "CP7 not a picture: 400" '[ "${out##*$'"'"'\n'"'"'}" = 400 ]'
out=$(python3 -c "
import json,sys
print(json.dumps({'text':'','pngs':[],'token':sys.argv[1]}))" "$TOK" | curl -s -w '\n%{http_code}' -H 'Content-Type: application/json' -d @- $U/api/chat)
check "CP8 no text and no picture: 400" '[ "${out##*$'"'"'\n'"'"'}" = 400 ]'
out=$(chp 1 5000 "$TOK" "")
check "CP9 picture only: sent as (picture)" '[ "${out##*$'"'"'\n'"'"'}" = 200 ] && python3 -c "import json,sys; d=json.loads(open(sys.argv[1]).readlines()[-1]); assert d[\"q\"]==\"(picture)\"" "$T/st/receptionist-chats.jsonl"'
F=$(find "$CP" -maxdepth 1 -type f | sort | head -1); touch -d "8 days ago" "$F"; OLD=${F##*/}
chp 1 5000 "$TOK" "purge" >/dev/null
check "CP10 file older than 7 days purged, fresh ones kept" '[ ! -e "$CP/$OLD" ] && [ "$(ls $CP | wc -l)" -ge 5 ]'
H=$(curl -s $U/api/chat/history/11111111-2222-3333-4444-555555555555)
check "CP11 history says how many pictures; chat.js shows them" '[[ "$H" == *"\"pics\": 5"* ]] && curl -s $U/chat.js | grep -q "picture\"+(x.t.pics>1" && curl -s $U/chat | grep -q "id=\"cpic\""'
C=$(curl -s $U/app.css)
check "CP12 chat polish (#512): Picture is an outline button, x sits on the corner, header links do not cover the subtitle" '[[ "$C" == *"#cpic,.uclr,.ubtns button,#tsreset{min-height:44px;"* && "$C" == *"#cpics button{position:absolute;top:-16px;right:-16px;width:44px;height:44px;"* && "$C" == *"#chathdr #links{position:static;margin:0;"* ]]'
check "CP13 reply button in a bubble (#514) uses the shared 44 px outline rule, body font" '[[ "$C" == *"#chatlog button.quote,#cpic,.uclr,"* && "$C" == *"#tsreset,#cpic,#chatlog button.quote{padding:0 1em}"* ]] && [[ "$C" != *"button.quote{margin-left:.6em;font-size"* ]]'
# #384: Focus is gone (the P0 button replaces it): /api/focus is 404
rm -f "$POSTED" "$SEC_ARGS"
out=$(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "{\"n\":7,\"token\":\"$TOK\"}" $U/api/focus)
check "FO1 /api/focus removed (#384): 404, nothing posted or queued" '[ "$out" = 404 ] && [ ! -e "$POSTED" ] && [ ! -e "$SEC_ARGS" ]'
J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); P=$(curl -s $U/); TJ=$(curl -s $U/top.js)
check "FO2 no Focus button left (#384): no mfoc, focb or api/focus in page, js, css" '[[ "$P$J$C" != *mfoc* && "$P$J$C" != *focb* && "$J" != *api/focus* ]]'
# #384: P0 button, pick mode, red bar (plan p0-all-hands.md step 3)
check "PU1 P0 button sits after Stop all in the stop bar (first button stays Stop all), redrawn with it" '[[ "$J" == *"b.appendChild(k);b.appendChild(p0btn());S.appendChild(b);S.appendChild(asgbtn());var ag=el(\"div\");ag.id=\"asgbars\";S.appendChild(ag);p0ui();asgget()}"* && "$J" == *"k.id=\"p0b\""* ]]'
check "PU2 red bar lives in the sticky title row, hidden, a status region" '[[ "$P" == *"</span><div id=\"p0bar\" role=\"status\" hidden></div></h1>"* ]]'
check "PU3 title height re-measured when the bar shows (sticky offsets)" '[[ "$TJ" == *"new ResizeObserver(hh);ro.observe(h);"* ]]'
check "PU4 a card tap in pick mode picks it (no open); each poll reads GET api/p0" '[[ "$J" == *"li.onclick=function(){if(PICK)return p0pick(i.n,li);"* && "$J" == *"function usage(){cstat();p0get();"* ]]'
check "PU5 texts: pick prompt, All hands, P0: #N, end asks first" '[[ "$J" == *"Tap the card to make P0"* && "$J" == *"\"All hands: #\"+n"* && "$J" == *"\"P0: #\"+n"* && "$J" == *"confirm(\"End P0 #\"+n"* ]]'
check "PU7 #467 bar adds (waiting for plan) while P0.pending is true for that card" '[[ "$J" == *"\"All hands: #\"+n+(p0&&p0.pending&&p0.card==n?\" (waiting for plan)\":\"\")"* ]]'
check "PU6 css: red bar and on-button from tokens, darkened pick, 44 px Cancel, busy still under reduced motion" '[[ "$C" == *"#p0bar{flex:1 0 100%"*"background:var(--stop);color:var(--on-accent)"* && "$C" == *"#stopbar #p0b.on{background:var(--stop)"* && "$C" == *"li.p0dark{filter:brightness(.55)"* && "$C" == *"#p0bar button{min-height:44px"* && "$C" == *"reduce){.pin.busy,#stopbar button.busy,"* ]]'
# #383: P0 all-hands (plan p0-all-hands.md step 2)
NL=$'\n'
p0() { curl -s -w '\n%{http_code}' -H 'Content-Type: application/json' -d "$1" $U/api/p0; }
P0F=$T/st/P0; REL=$T/st/P0-release; rm -f "$POSTED" "$SEC_ARGS" "$P0F"
fld() { grep "repos/o/r/issues/$1/issue-field-values" "$POSTED" 2>/dev/null | grep -c "value\]=$2\""; }
p0j() { python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print(d['card'],d['old'],d['who'],type(d['when']).__name__)" "$P0F"; }
out=$(p0 '{"n":8,"token":"wrong"}')
check "AH1 p0, wrong token: 403, nothing posted, queued or stored" '[ "${out##*"$NL"}" = 403 ] && [ ! -e "$POSTED" ] && [ ! -e "$SEC_ARGS" ] && [ ! -e "$P0F" ]'
out=""; for b in '"n":"8",' '"n":0,' '"end":1,' '"n":8,"end":true,' ''; do r=$(p0 "{$b\"token\":\"$TOK\"}"); out="$out${r##*"$NL"}"; done
check "AH2 p0, bad bodies (n string or 0, end not true, both, neither): 400 each, nothing done" '[ "$out" = 400400400400400 ] && [ ! -e "$POSTED" ] && [ ! -e "$SEC_ARGS" ] && [ ! -e "$P0F" ]'
out=$(p0 "{\"n\":8,\"token\":\"$TOK\"}")
check "AH3 pick #8: 200, Priority field P0, STATE/P0 = card 8, old P1 (its label), who, when" '[ "${out##*"$NL"}" = 200 ] && [ "$(fld 8 P0)" = 1 ] && [ "$(p0j)" = "8 P1 user1 int" ] && [ ! -e "$P0F.tmp" ]'
A=$(cat "$SEC_ARGS" 2>/dev/null)
check "AH4 pick: secretary item kind p0 names #8 and the p0-of-8 label" '[[ "$A" == "add-local"$NL"p0"$NL"P0 o/r#8: all hands"$NL*"p0-of-8"* ]] && [[ "$A" != *"replaces"* ]]'
check "AH5 GET /api/p0 returns the record (the app reads it on load)" '[ "$(curl -s $U/api/p0 | python3 -c "import json,sys; print(json.load(sys.stdin)[\"card\"])")" = 8 ]'
# #467: STATE/P0-pending (router) -> "pending" in the record
pend() { curl -s $U/api/p0 | python3 -c "import json,sys; print(json.load(sys.stdin)[\"pending\"])"; }
check "AH5b no P0-pending file: pending false" '[ "$(pend)" = False ]'
echo '{"card":8,"key":"8 1","queued":true}' >"$T/st/P0-pending"
check "AH5c P0-pending for #8: pending true" '[ "$(pend)" = True ]'
echo '{"card":5}' >"$T/st/P0-pending"
check "AH5d P0-pending for another card: pending false" '[ "$(pend)" = False ]'
rm -f "$T/st/P0-pending"
rm -f "$POSTED" "$SEC_ARGS"; out=$(p0 "{\"n\":8,\"token\":\"$TOK\"}")
check "AH6 pick #8 again: 200, no write, no item, old stays P1 (not P0)" '[ "${out##*"$NL"}" = 200 ] && [ ! -e "$POSTED" ] && [ ! -e "$SEC_ARGS" ] && [ "$(p0j)" = "8 P1 user1 int" ]'
mkdir -p "$REL"; touch "$REL/claude3"; out=$(p0 "{\"n\":7,\"token\":\"$TOK\"}"); A=$(cat "$SEC_ARGS" 2>/dev/null)
check "AH7 pick #7 replaces #8: #8 gets its stored P1 back, STATE/P0 = 7 old P3, releases cleared" '[ "${out##*"$NL"}" = 200 ] && [ "$(fld 7 P0)" = 1 ] && [ "$(fld 8 P1)" = 1 ] && [ "$(p0j)" = "7 P3 user1 int" ] && [ -z "$(ls -A "$REL")" ] && [[ "$A" == *"replaces P0 #8 (back to P1)"* ]]'
rm -f "$POSTED" "$SEC_ARGS"; touch "$REL/claude3" "$GH_NEW"_p1fail; out=$(p0 "{\"end\":true,\"token\":\"$TOK\"}"); rm -f "$GH_NEW"_p1fail
check "AH8 End P0, priority write fails: 502, STATE/P0 and releases kept (retry works), nothing queued" '[ "${out##*"$NL"}" = 502 ] && [ "$(p0j)" = "7 P3 user1 int" ] && [ -e "$REL/claude3" ] && [ ! -e "$SEC_ARGS" ]'
rm -f "$POSTED"; out=$(p0 "{\"end\":true,\"token\":\"$TOK\"}"); A=$(cat "$SEC_ARGS" 2>/dev/null)
check "AH9 End P0: #7 gets P1 (#379: not its old P3), STATE/P0 and releases gone, p0 item says ended" '[ "${out##*"$NL"}" = 200 ] && [ "$(fld 7 P1)" = 1 ] && [ "$(fld 7 P3)" = 0 ] && [ ! -e "$P0F" ] && [ -z "$(ls -A "$REL")" ] && [[ "$A" == "add-local"$NL"p0"$NL"P0 o/r#7 ended"$NL* ]] && [ "$(curl -s $U/api/p0)" = null ]'
check "AH10 picks and the end are in the activity log (#177)" 'grep -q "\"action\": \"p0\", \"n\": 8" "$T/st/app-audit.jsonl" && grep -q "\"action\": \"p0 end\", \"n\": 7" "$T/st/app-audit.jsonl"'
rm -f "$POSTED" "$SEC_ARGS"; out=$(p0 "{\"end\":true,\"token\":\"$TOK\"}")
check "AH11 End with no P0: 200, nothing written or queued" '[ "${out##*"$NL"}" = 200 ] && [ ! -e "$POSTED" ] && [ ! -e "$SEC_ARGS" ]'
touch "$GH_NEW"_fieldfail; out=$(p0 "{\"n\":7,\"token\":\"$TOK\"}"); rm -f "$GH_NEW"_fieldfail
check "AH12 pick, P0 write fails: 502, no STATE/P0, nothing queued" '[ "${out##*"$NL"}" = 502 ] && [ ! -e "$P0F" ] && [ ! -e "$SEC_ARGS" ]'
cp "$T/sec" "$T/sec.ok"; printf '#!/bin/sh\necho "db locked" >&2; exit 1\n' > "$T/sec"
out=$(p0 "{\"n\":7,\"token\":\"$TOK\"}"); mv "$T/sec.ok" "$T/sec"; rm -f "$P0F"
check "AH13 pick, queue fails: 502 says P0 set but not queued (STATE/P0 was written)" '[ "${out##*"$NL"}" = 502 ] && [[ "$out" == *"P0 set but not queued: db locked"* && "$out" == *"\"card\": 7"* ]]'

NL=$'\n'
check "LK7 injected code starts a new statement (CI: \"})var\" broke app.js)" '[[ "$J" == *";${NL}var LK=0"* && "$CJ" == *";${NL}var LK=0"* && "$J" != *"})var LK"* ]]'

# #336: memory/restart guards (own file; CI runs only this script)
out=$(SOAK_SECONDS=20 bash "$(dirname "$0")/test_comms_app_memory.sh" 2>&1)
check "MEM1 memory and restart guards pass (#336, tests/test_comms_app_memory.sh)" '[ "${out##*failed }" = 0 ]'

# #261: login gate (own file; CI runs only this script)
out=$(bash "$(dirname "$0")/test_comms_app_login.sh" 2>&1)
check "LG1 login gate tests pass (#261, tests/test_comms_app_login.sh)" '[ "${out##*failed }" = 0 ]'

# #110: JS error log (unit tests in test_client_errors.py)
ce() { curl -s -w '%{http_code}' -H 'Content-Type: application/json' -d "$1" $U/api/client-error; }
out=$(ce "{\"token\":\"$TOK\",\"msg\":\"boom\",\"src\":\"app.js\",\"line\":3}")
check "CE1 client-error: good report 200, one JSON line in STATE" '[ "${out: -3}" = 200 ] && [ "$(wc -l < "$T/st/client-errors.jsonl")" = 1 ] && grep -q boom "$T/st/client-errors.jsonl"'
out=$(ce "{\"token\":\"$TOK\",\"msg\":5}")
check "CE2 client-error: bad body 400" '[ "${out: -3}" = 400 ]'
out=$(ce '{"token":"x","msg":"boom"}')
check "CE3 client-error: wrong token 403, not logged" '[ "${out: -3}" = 403 ] && [ "$(wc -l < "$T/st/client-errors.jsonl")" = 1 ]'
out=$(curl -s $U/help.js)
check "CE4 help.js reports window errors to api/client-error" '[[ "$out" == *"api/client-error"* && "$out" == *"unhandledrejection"* && "$out" == *"n>=10"* ]]'
out=$(python3 -I "$(dirname "$0")/test_client_errors.py" 2>&1)
check "CE5 client_errors unit tests pass (#110, tests/test_client_errors.py)" '[ "${out##*failed }" = 0 ]'

# #542: drag order of Queued cards (unit tests in test_queue_order.py)
qo() { curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "$1" $U/api/queue-order; }
qlist() { curl -s "$U/api/list?fresh=1" | python3 -I -c "
import json,sys
d=json.load(sys.stdin); r=d if isinstance(d,list) else d['items']
print(' '.join(str(i['n']) for i in r if i.get('q'))[:15])"; }
rm -f "$T/st/queue-order.json"; touch "$GH_MANY"; before=$(qlist)
out=$(qo "{\"n\":101,\"before\":100,\"token\":\"wrong\"}")
check "QO1 queue-order, wrong token: 403, nothing saved" '[ "$out" = 403 ] && [ ! -e "$T/st/queue-order.json" ]'
out=$(qo "{\"n\":\"4\",\"before\":1,\"token\":\"$TOK\"}")
check "QO2 queue-order, bad n: 400" '[ "$out" = 400 ]'
out=$(qo "{\"n\":4,\"before\":100,\"token\":\"$TOK\"}")
check "QO3 queue-order: a card not Queued (Needs you) is refused, 409" '[ "$out" = 409 ] && [ ! -e "$T/st/queue-order.json" ]'
out=$(qo "{\"n\":101,\"before\":100,\"token\":\"$TOK\"}"); after=$(qlist);
check "QO4 queue-order: drop 101 above 100 saves it; list shows 101 first" '[ "$out" = 200 ] && [ "$before" = "100 101 102 103" ] && [ "$after" = "101 100 102 103" ] && [[ "$(cat "$T/st/queue-order.json")" == "[101, 100, 102,"* ]]'
out=$(qo "{\"n\":101,\"before\":0,\"token\":\"$TOK\"}")
check "QO5 queue-order: drop 101 at the end: 100 102 103 104 first" '[ "$out" = 200 ] && [ "$(qlist)" = "100 102 103 104" ]'
out=$(qo "{\"n\":102,\"before\":0,\"token\":\"$TOK\"}"); touch "${GH_MANY}_p0"
check "QO7 queue-order: a new P0 card (not saved) lists above saved P3 cards" '[ "$out" = 200 ] && [ "$(qlist)" = "140 100 103 104" ]'
out=$(qo "{\"n\":103,\"before\":140,\"token\":\"$TOK\"}"); before=$(cat "$T/st/queue-order.json")
check "QO8 queue-order: a P3 card dropped above the P0 card: 409, nothing saved" '[ "$out" = 409 ] && [ "$(cat "$T/st/queue-order.json")" = "$before" ] && [ "$(qlist)" = "140 100 103 104" ]'
rm -f "$T/st/queue-order.json" "$GH_MANY" "${GH_MANY}_p0"
out=$(python3 -I "$(dirname "$0")/test_queue_order.py" 2>&1)
check "QO6 queue_order unit tests pass (#542, tests/test_queue_order.py)" '[ "${out##*failed }" = 0 ]'

# #577: priority menu on the issue page (#8 has label P1 in fake gh)
pr() { curl -s -w '\n%{http_code}' -H 'Content-Type: application/json' -d "$1" $U/api/prio; }
rm -f "$POSTED" "$P0F"; out=$(pr '{"n":8,"p":"P2","token":"wrong"}')
check "PM1 prio, wrong token: 403, nothing written" '[ "${out##*"$NL"}" = 403 ] && [ ! -e "$POSTED" ]'
out=""; for b in '"n":8,"p":"P9"' '"n":8,"p":"P0"' '"n":8,"p":2' '"n":"8","p":"P2"' '"n":true,"p":"P2"' '"p":"P2"'; do r=$(pr "{$b,\"token\":\"$TOK\"}"); out="$out${r##*"$NL"}"; done
check "PM2 prio, bad bodies (P9, P0, number, n string/bool/missing): 400 each, nothing written" '[ "$out" = 400400400400400400 ] && [ ! -e "$POSTED" ]'
out=$(pr "{\"n\":8,\"p\":\"P1\",\"token\":\"$TOK\"}")
check "PM3 prio, same value (P1 -> P1): 200 same, no write" '[ "${out##*"$NL"}" = 200 ] && [[ "$out" == *"\"same\":true"* ]] && [ ! -e "$POSTED" ]'
out=$(pr "{\"n\":8,\"p\":\"P3\",\"token\":\"$TOK\"}")
check "PM4 prio, P1 -> P3: 200, Priority field P3 written for #8, logged" '[ "${out##*"$NL"}" = 200 ] && [ "$(fld 8 P3)" = 1 ] && grep -q "\"action\": \"prio P3\", \"n\": 8" "$T/st/app-audit.jsonl"'
rm -f "$POSTED"; echo '{"card":8,"old":"P1","who":"user1","when":1}' >"$P0F"; out=$(pr "{\"n\":8,\"p\":\"P2\",\"token\":\"$TOK\"}"); rm -f "$P0F"
check "PM5 prio of the P0 card: 409, nothing written" '[ "${out##*"$NL"}" = 409 ] && [ ! -e "$POSTED" ]'
out=$(pr "{\"n\":8,\"p\":\"P4\",\"token\":\"$TOK\"}")
check "PM6 prio, field write fails: 502 with the error" '[ "${out##*"$NL"}" = 502 ] && [[ "$out" == *"error"* ]]'
P=$(curl -s $U/); J=$(curl -s $U/app.js); C=$(curl -s $U/app.css)
check "PM7 page: chip is a Priority select P0 (locked) P1-P4; JS posts api/prio, skips same value, reloads list" '[[ "$P" == *"<select id=\"mp\" aria-label=\"Priority\" hidden><option value=\"0\" disabled>P0</option><option value=\"1\">P1</option>"*"<option value=\"4\">P4</option></select>"* && "$J" == *"if(v==old)return;"* && "$J" == *"fetch(\"api/prio\""* && "$J" == *"LASTJ=\"\";load(true);liveIssue()"* && "$J" == *"s.disabled=p==0"* ]]'
check "PM8 css: priority select is a 44 px tap target from tokens" '[[ "$C" == *"#mp{font:inherit;color:var(--muted)"*"min-height:44px"* ]]'
check "VF1 Verify deck, no browser: lowest card first, problem: prefix, OK quick button first (#574)" '[[ "$J" == *"function vfcards(d){"*".sort(function(a,b){return a.n-b.n}).map(function(i){return{id:i.n,n:i.n"* && "$J" == *"d==\"problem\"?\"problem: \"+t:t"* && "$J" == *"quick:[[OKT,\"deckyes\"],[VFT,\"decknot\"]]"* ]]'

out=$(python3 -I "$(dirname "$0")/test_issue_route.py" 2>&1)
check "IR1 issue route fetched once, before page.route (#378, tests/test_issue_route.py)" '[ "${out##*failed }" = 0 ]'
out=$(python3 -I "$(dirname "$0")/test_safe_route.py" 2>&1)
check "SR1 late route.fulfill is swallowed, guard (#378, tests/test_safe_route.py)" '[ "${out##*failed }" = 0 ]'
out=$(python3 -I "$(dirname "$0")/test_now_route.py" 2>&1)
check "NR1 #643 fixture answers api/list at once, no fetch (#867, tests/test_now_route.py)" '[ "${out##*failed }" = 0 ]'

out=$(python3 -I "$(dirname "$0")/test_p0_chips.py" 2>&1)
check "P0C1 P0 chips on Now cards (#544, tests/test_p0_chips.py)" '[ "${out##*failed }" = 0 ]'
out=$(python3 -I "$(dirname "$0")/test_now_why.py" 2>&1)
check "NW1 Now card with no running worker shows why (#650, tests/test_now_why.py)" '[ "${out##*failed }" = 0 ]'
out=$(python3 -I "$(dirname "$0")/test_idle_reason.py" 2>&1)
check "IW1 idle worker says why: no cards / RAM (#812, tests/test_idle_reason.py)" '[ "${out##*failed }" = 0 ]'

out=$(python3 -I "$(dirname "$0")/test_drag_hint.py" 2>&1)
check "DH1 drag hint clears, drag only from handle (#615, tests/test_drag_hint.py)" '[ "${out##*failed }" = 0 ]'
out=$(python3 -I "$(dirname "$0")/test_new_issue_timeout.py" 2>&1)
check "NT1 new issue form time limit (#894, tests/test_new_issue_timeout.py)" '[ "${out##*failed }" = 0 ]'
out=$(python3 -I "$(dirname "$0")/test_list_error_reply.py" 2>&1)
check "LE1 error reply is never the list (#796, tests/test_list_error_reply.py)" '[ "${out##*failed }" = 0 ]'
out=$(python3 -I "$(dirname "$0")/test_sticky_ubar.py" 2>&1)
check "SU1 icon row sticky, alarm on Stop all row (#641, tests/test_sticky_ubar.py)" '[ "${out##*failed }" = 0 ]'
out=$(python3 -I "$(dirname "$0")/test_header_button_gap.py" 2>&1)
check "HG1 Back and priority apart, 48 px, 8 px gap (#724, tests/test_header_button_gap.py)" '[ "${out##*failed }" = 0 ]'
out=$(python3 -I "$(dirname "$0")/test_sched_triggers.py" 2>&1)
check "ST1 Scheduled tasks section above the list, newest first, capped, empty text (#832, tests/test_sched_triggers.py)" '[ "${out##*failed }" = 0 ]'

check "UW1 #1008 sub-page back link and Usage stats link are 44 px tall (375 px UX walk)" 'C=$(curl -s $U/app.css); [[ "$C" == *"body.stats>a:first-of-type,#ustats{display:inline-block;min-height:44px;"* ]]'
out=$(python3 -I "$(dirname "$0")/test_css_lint.py" 2>&1)
check "CL1 CSS lint: no missing \";\" or colon (#731, tests/test_css_lint.py)" '[ "${out##*failed }" = 0 ]'

