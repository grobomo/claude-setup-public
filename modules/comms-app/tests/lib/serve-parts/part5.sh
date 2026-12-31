# shellcheck shell=bash
# Part 5 of test_serve_comms_app.sh, sourced by it (#1048): one
# file of 1900 lines made shellcheck use 400+ MB. Same shell, same
# variables; shellcheck sees each part alone, so SC2154 is off.
# shellcheck disable=SC2016,SC2034,SC2086,SC2154,SC2317,SC2329
# #646: data for one pinned Queued card (#4, fake-gh _pin4); the page draws it in Pinned and in
# its group, hides the list copy only for Now, and keeps drag on the list copy
touch "$GH_NEW"_pin4; pp "{\"n\":4,\"on\":true,\"token\":\"$TOK\"}" >/dev/null; out=$(curl -s $U/api/list); rm -f "$GH_NEW"_pin4
check "PQ1 pinned Queued card: pin set, not Now, so a Pinned row and a Queued row (#646)" 'echo "$out" | python3 -I -c "
import json,sys
d=json.load(sys.stdin); r=d if isinstance(d,list) else d[\"items\"]
c=[i for i in r if i[\"n\"]==4][0]
assert c.get(\"pin\") is True and c[\"status\"]==\"Queued\", c
assert not any(i.get(\"pin\",False) for i in r if i[\"n\"]!=4)"'
check "PQ2 render: Pinned row for every pin; list copy hidden only for Now; one list row per card (#646)" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(pin)row(i,Pn,0);"* && "$J" == *"row(i,L,nw)"* && "$J" != *"row(i,L,pin||nw)"* && "$J" == *"Nw.appendChild(grp(\"Now\"));nowband(d,Nw)"* && "$J" == *"row(i,Nw,0)}"* && "$J" == *"row(i,L,nw)});"* ]]'
check "PQ3 drag handle only on the list copy, so it shows on a pinned Queued card there (#542, #646)" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(i.q&&T_.id==\"list\"&&!pc){"* && "$J" == *"li.insertBefore(dragb(i),li.firstChild)"* ]]'
check "PQ4 pin button on every copy; search shows the list copy only, Pinned block hides (#646)" 'J=$(curl -s $U/app.js); [[ "$J" == *"function pinb"* && "$J" == *"q?(!li.dataset.d||SDONE)&&"* && "$J" == *"\$(\"pins\").hidden=!!q"* ]]'
check "PN6 page: #pins above #list, pin button; block scrolls, not sticky (#175)" 'curl -s $U/ | grep -q "<ul id=\"pins\" hidden></ul><ul id=\"list\">" && J=$(curl -s $U/app.js) && [[ "$J" == *"function pinb"* && "$J" == *"api/pin"* ]] && curl -s $U/app.css | grep -qF "#pins{border-bottom:1px solid var(--line);margin:0}" && ! curl -s $U/app.css | grep -q "#pins{[^}]*sticky"'
check "CJ1 chat.js add(): append not inside a // comment (#144)" 'J=$(curl -s $U/chat.js); [[ "$J" == *$'"'"'\n$("chatlog").appendChild(d);d.scrollIntoView();return d}'"'"'* && "$J" != *'"'"'below$("chatlog")'"'"'* ]]'
check "CJ2 served JS: no // comment with code after it on the line (#144)" 'for f in app.js help.js chat.js top.js; do curl -s $U/$f; echo; done | python3 -c "import re,sys; b=[l[-70:] for l in sys.stdin.read().split(chr(10)) if re.search(r\"(?<![:\\\\])// .*[;}]\\s*$\", l)]; assert not b, b"'
check "OL1 chat #N opens the todo card, not GitHub (#146)" 'C=$(curl -s $U/chat.js); [[ "$C" == *"a.href=\"./?open=\"+m[1]"* && "$C" == *"parent.postMessage({open:n},location.origin)"* && "$C" != *"github.com/\"+R"* ]]'
check "OL2 todo app opens ?open=N and same-origin messages; chat panel minimizes (#146)" 'J=$(curl -s $U/app.js); [[ "$J" == *"[?&]open=(\\d{1,7})"* && "$J" == *"e.origin===location.origin&&e.data&&e.data.open"* ]] && curl -s $U/help.js | grep -q "e.source===fr.contentWindow"'
check "OK1 Verify cards get a one-tap 'Good, close it' that posts to api/reply (#160)" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(i.status==\"Verify\")li.appendChild(okb(i))"* && "$J" == *"var OKT=\"Good, this can be closed\""* && "$J" == *"fetch(\"api/reply\""*"body:JSON.stringify({n:i.n,text:OKT,token:T})"* && "$J" == *"b.onclick=function(e){e.stopPropagation();if(/ on/.test(b.className))return;set(true);fetch(\"api/reply\""* ]]'
check "OK2 check-mark button stays pressed until the card leaves Verify (#164)" 'J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); [[ "$J" == *"set(localStorage.getItem(k)==\"1\")"* && "$J" == *"if(!r.ok)throw r.status;localStorage.setItem(k,\"1\")"* && "$J" == *"else localStorage.removeItem(\"ok\"+i.n)"* && "$J" == *"b.appendChild(cksvg())"* && "$C" == *".okb.on{"* && "$C" == *".okb{flex:none;align-self:center;margin-left:auto;width:1.7em;height:1.7em"* && "$J" != *"Good, close it\");b.title"* ]]'
echo "#7 [Verify] done" >> "$T/st/board-snapshot.txt"
vf() { curl -s "$U/api/issue/$1?show=6" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['ask'], d['verify'])"; }
v7=$(vf 7); v5=$(vf 5); sed -i '/^#7 /d' "$T/st/board-snapshot.txt"
pf() { curl -s "$U/api/issue/2" | python3 -c "import json,sys; print(json.load(sys.stdin)['pin'])"; }
p0=$(pf); touch "$GH_NEW"_pin2; pp "{\"n\":2,\"on\":true,\"token\":\"$TOK\"}" >/dev/null; p1=$(pf); rm -f "$GH_NEW"_pin2
check "PN9 issue view: pin false, true after pin tap (#253)" '[ "$p0$p1" = FalseTrue ]'
check "PN10 issue page: pin button in #mpin, redraws (#253)" 'J=$(curl -s $U/app.js); [[ "$J" == *'"'"'pinb({n:d.n,pin:d.pin},function(){LASTJ="";liveIssue()})'"'"'* ]]'
check "OK3 issue view: Verify card, no question -> verify true (#164)" '[ "$v7" = "[] True" ]'
check "OK4 not in Verify -> verify false (#164)" '[ "$v5" = "['"'"'a'"'"', '"'"'b'"'"', '"'"'Explain first'"'"'] False" ]'
check "OK5 #284 app no longer hardcodes 'Good, close it' on Verify; buttons come from the rule table" 'J=$(curl -s $U/app.js); [[ "$J" != *"function okg"* && "$J" != *"okg()"* ]]'
check "OK6 #284 issue JSON carries the table state" 'curl -s $U/api/issue/5 | grep -q "\"state\": \"question\""'
check "OK7 check mark is centered in its row like the pin (#164)" 'C=$(curl -s $U/app.css); [[ "$C" == *".okb{flex:none;align-self:center;"* ]]'
check "PN7 pin tap: instant on/busy + aria-pressed, undo on error (#145)" 'J=$(curl -s $U/app.js); [[ "$J" == *'"'"'b.disabled=true;b.classList.toggle("on",!i.pin);b.classList.add("busy");b.setAttribute("aria-pressed",!i.pin)'"'"'* && "$J" == *'"'"'b.classList.remove("busy");b.classList.toggle("on",!!i.pin)'"'"'* ]]'
check "PN8 pin busy pulse; none with reduced motion (#145)" 'C=$(curl -s $U/app.css); [[ "$C" == *".pin.busy{animation:pinb"* && "$C" == *"@media (prefers-reduced-motion:reduce){.pin.busy,#stopbar button.busy,#nowl .wkb.busy,#cstat .wkb.busy{animation:none}}"* ]]'
check "BK1 #168: link in an issue pushes it; back pops it" 'J=$(curl -s $U/app.js); [[ "$J" == *"if(n==cur){open_(n);return}if(!\$(\"modal\").hidden)BACK.push([cur,"* && "$J" == *"]);open_(n,\"\")}"* && "$J" == *"var p=BACK.pop();open_(p[0],p[1]);return}closeSheet()"* && "$J" == *"replace(/^#\d+ /,\"\")"* ]]'
check "BK2 #168: hold back 1 s = list; both buttons" 'J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); [[ "$J" == *"HELD=true;BACK=[];"* && "$J" == *"},1000)"* && "$J" == *"hold(\"close\");hold(\"back\")"* && "$C" == *"#close.held,#back.held{opacity:.5}"* ]]'
check "BK3 #168: opening from the list clears the stack" '[[ "$(curl -s $U/app.js)" == *"BACK=[];open_(i.n,i.title)}"* ]]'
check "HM1 #208: the Claude todo title is a link to the list" '[[ "$(curl -s $U/)" == *"<h1 id=\"apphdr\" class=\"hdr\"><a id=\"home\" href=\"./\" title=\"Back to the todo list\">Claude todo</a>"* ]] && curl -s $U/app.css | grep -q "#home{color:inherit;text-decoration:none;padding:.6em 0;margin:-.6em 0;white-space:nowrap}"'
check "HM1b #1012: the title never wraps (one line at 375 px)" 'curl -s $U/app.css | grep -q "#home{[^}]*white-space:nowrap"'
check "HM2 #208: title tap shuts every sheet/panel, clears the back stack, goes to the top" 'J=$(curl -s $U/app.js); [[ "$J" == *"function home(e){if(e)e.preventDefault();BACK=[];HELD=false;"* && "$J" == *"if(!\$(\"modal\").hidden)closeSheet();if(!\$(\"newmodal\").hidden)\$(\"newclose\").click();if(!\$(\"setmodal\").hidden)\$(\"setclose\").click();"* && "$J" == *"if(m)m.hidden=true;if(p&&!p.hidden)\$(\"cpmin\").click();scrollTo(0,0);if(n)load(1)}"* && "$J" == *"\$(\"home\").onclick=home;"* ]]'
check "HM3 #208: a tap on the dimmed title above a sheet (backdrop) goes home too" 'J=$(curl -s $U/app.js); [[ "$J" == *"[\"modal\",\"newmodal\",\"setmodal\"].forEach(function(i){\$(i).addEventListener(\"click\",function(e){if(e.target!==this)return;"* && "$J" == *"var r=\$(\"home\").getBoundingClientRect();if(e.clientX>=r.left&&e.clientX<=r.right&&e.clientY>=r.top&&e.clientY<=r.bottom)home(e)})});"* ]]'
check "HM4 #208: conv view keeps the title on top of the issue page" 'C=$(curl -s $U/app.css); [[ "$C" == *"body.conv:has(#modal:not([hidden])) h1{position:fixed;top:0;"* && "$C" == *"body.conv #box{inset:var(--hh,2.6em) 0 0 0;"* ]]'
# #177: audit log of app actions
A=$T/st/app-audit.jsonl
apost() { curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "$2" "$U/api/$1"; }
al() { wc -l < "$A" 2>/dev/null || echo 0; }
c0=$(al); r1=$(apost reply "{\"n\":5,\"text\":\"AUDITSECRET words\",\"token\":\"$TOK\"}"); c1=$(al)
check "AL1 a comment adds one line: who, ip, action, issue (#177)" '[ "$r1" = 200 ] && [ $((c1-c0)) = 1 ] && tail -1 "$A" | python3 -c "import json,sys; d=json.load(sys.stdin); assert (d[\"who\"],d[\"ip\"],d[\"action\"],d[\"n\"])==(\"user1\",\"127.0.0.1\",\"comment\",5), d"'
check "AL2 no message text, only known keys; mode 600 (#177)" '! grep -q AUDITSECRET "$A" && [ "$(stat -c %a "$A")" = 600 ] && python3 -c "import json,sys; [(_ for _ in ()).throw(SystemExit(k)) for l in open(sys.argv[1]) for k in json.loads(l) if k not in (\"t\",\"who\",\"ip\",\"action\",\"n\")]" "$A"'
r2=$(apost react "{\"n\":5,\"id\":\"body\",\"content\":\"nope\",\"token\":\"$TOK\"}"); r3=$(apost reply "{\"n\":5,\"text\":\"x\",\"token\":\"bad\"}"); c2=$(al)
check "AL3 refused actions are not logged (#177)" '[ "$r2" = 400 ] && [ "$r3" = 403 ] && [ "$c2" = "$c1" ]'
grep -qx '{"t": [0-9]*, "who": "user1", "ip": "127.0.0.1", "action": "react", "n": [0-9]*}' "$A"; ra=$?
grep -q '"action": "pin"' "$A"; rp_=$?
check "AL4 earlier react and pin were logged (#177)" '[ $ra = 0 ] && [ $rp_ = 0 ]'
pg=$(curl -s $U/activity)
check "AL5 /activity: newest first, max 50, issue link; settings links it (#177)" '[[ "$pg" == *"<table id=\"atab\">"* && "$pg" == *"<td>Wrote a comment</td><td><a href=\"./?open=5\">#5</a>"* ]] && [ "$(echo "$pg" | grep -o "<tr><td>" | wc -l)" -le 50 ] && [ "$(echo "$pg" | grep -o "<tr><td>[^<]*</td><td>[^<]*</td><td class=\"ip\">[^<]*</td><td>[^<]*</td>" | head -1 | grep -c comment)" = 1 ] && curl -s $U/ | grep -q "<a id=\"actlink\" href=\"activity\">"'
# #283: paging by cursor; 130 lines appended (issues 1000..1129)
cp "$A" "$T/audit.pre"; n0=$(wc -l < "$A")
python3 -c 'import json,time; t=int(time.time()); print("".join(json.dumps({"t": t+i, "who": "user1", "ip": "127.0.0.1", "action": "comment", "n": 1000+i})+"\n" for i in range(130)), end="")' >> "$A"
pgall=$(python3 - "$U" <<'PY'
import json, sys, urllib.request
u, b, got, sizes = sys.argv[1], None, [], []
while True:
    d = json.load(urllib.request.urlopen(u + "/api/activity" + ("" if b is None else "?before=%d" % b)))
    sizes.append(len(d["rows"])); got += [r["n"] for r in d["rows"]]
    if d["next"] is None: break
    b = d["next"]
big = [n for n in got if n and n >= 1000]
print(sizes[0], len(got), got[:3], len(big) == len(set(big)) == 130)
PY
)
out="$pgall"; check "AL10 /api/activity pages 50 at a time, newest first, to the end, no repeats (#283)" '[[ "$pgall" == "50 $((n0+130)) [1129, 1128, 1127] True" ]]'
n1=$(curl -s "$U/activity" | grep -o "data-next=\"[0-9]*\"")
check "AL11 /activity: 50 rows, cursor for the rest, loads activity.js (#283)" '[ "$n1" = "data-next=\"$((n0+130-50))\"" ] && curl -s $U/activity | grep -q "<script src=\"activity.js\">" && curl -s $U/activity.js | grep -q "api/activity?before="'
check "AL12 bad cursor: 0 or past the end gives an empty page / newest, no error (#283)" '[ "$(curl -s "$U/api/activity?before=0")" = "{\"rows\": [], \"next\": null}" ] && curl -s "$U/api/activity?before=999999" | grep -q "\"next\": $((n0+130-50))" && [ "$(curl -s -o /dev/null -w %{http_code} "$U/api/activity?before=x")" = 200 ]'
# #1047: Alerts = newest comments of fixed issues
out=$(curl -s $U/api/alerts)
check "AA1 /api/alerts: 50 newest of 61 comments, newest first, both issues" '[ "$(echo "$out" | python3 -c "import json,sys;d=json.load(sys.stdin);print(len(d),d[0][\"target\"],d[1][\"body\"][:9],d[-1][\"at\"])")" = "50 o/alerts#2 SSH login 2026-12-01T10:11:00Z" ]'
pg=$(curl -s $U/alerts)
check "AA2 /alerts: first line only, escaped, links to the comment, target shown" '[[ "$pg" == *"<a href=\"https://github.com/o/alerts/issues/2#issuecomment-900\">VPN login</a>"* && "$pg" == *"SSH login &lt;b&gt;x&lt;/b&gt; 59</a>"* && "$pg" != *"second line"* && "$pg" == *"o/alerts#1"* && "$pg" != *"issuecomment-110\""* ]]'
check "AA3 settings links Alerts (#402)" 'curl -s $U/ | grep -q "<a id=\"alertlink\" href=\"alerts\">"'
cp "$T/audit.pre" "$A"
mv "$A" "$T/audit.bak"; mkdir "$A"; r4=$(apost reply "{\"n\":5,\"text\":\"x\",\"token\":\"$TOK\"}"); rmdir "$A"; mv "$T/audit.bak" "$A"
check "AL6 broken log file: the comment still posts, error logged (#177)" '[ "$r4" = 200 ] && grep -q "comms-app: audit log failed" "$T/log"'
out=$(cd "$T" && printf '192.0.2.1=amy\n# c\n192.0.2.5=bob\n192.0.2.9=Bad\n' > wgp && STATE_DIR=$T/u COMMS_REPO=o/r GH=$T/gh WG_PEOPLE_FILE=$T/wgp COMMS_PEOPLE="192.0.2.5=cat" python3 -I -c "
import importlib.util,json,os,sys,time; sys.argv=['x']
sp=importlib.util.spec_from_file_location('m','$S'); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
assert m.PEOPLE=={'192.0.2.1':'amy','192.0.2.5':'cat'}, m.PEOPLE
now=time.time(); old=now-91*86400
m.audit('192.0.2.1','comment',3,now=old); m.audit('192.0.2.5','react',4,now=old+86400*2)
assert len(m.audit_read())==2
m.audit('192.0.2.9','new',True,now=now)
r=m.audit_read(); assert [e['action'] for e in r]==['react','new'], r
assert r[1]['who']=='guest' and 'n' not in r[1], r
print('ok')" 2>&1)
check "AL7 names: wg file + private override; 90-day prune; bool n dropped (#177)" '[ "$out" = ok ]'
# #187: browser live view (frames from control-browser.py live)
L=$T/live; mkdir -p "$L"
lj=$(curl -s $U/live.json); lc=$(curl -s -o /dev/null -w '%{http_code}' $U/live.jpg)
check "BL1 no frame: off, age null, live.jpg 404 (#187)" '[ "$lj" = "{\"url\": \"\", \"age\": null, \"off\": true, \"ft\": \"\"}" ] && [ "$lc" = 404 ]'
printf '\377\330\377FRAME' > "$L/live.jpg"; echo '{"url": "https://example.org/<x>"}' > "$L/live.json"
lj=$(curl -s $U/live.json); lt=$(curl -s -o "$T/got.jpg" -w '%{content_type}' $U/live.jpg)
check "BL2 fresh frame: on, url, same bytes, image/jpeg (#187)" '[[ "$lj" == *"\"url\": \"https://example.org/<x>\""* && "$lj" == *"\"off\": false"* ]] && cmp -s "$T/got.jpg" "$L/live.jpg" && [ "$lt" = image/jpeg ]'
touch -d '-20 seconds' "$L/live.jpg"; lj=$(curl -s $U/live.json)
check "BL3 frame older than 15 s: off (#187)" '[[ "$lj" == *"\"off\": true"* ]]'
lp=$(curl -s $U/live); ls_=$(curl -s $U/live.js); pg0=$(curl -s $U/)
check "BL4 /live: tap image + password-style box, no autofill; settings links it (#187)" '[[ "$lp" == *"<img id=\"limg\""* && "$lp" == *"<input id=\"ltext\" type=\"password\" maxlength=\"500\" autocomplete=\"off\" autocapitalize=\"off\""* && "$lp" == *"never the text"* && "$lp" != *"View only"* && "$ls_" == *"api/browser-tap"* && "$ls_" == *"tx.value = \"\""* && "$pg0" == *"<a id=\"livelink\" href=\"live\">"* ]]'
# #187 login view input: fake input-browser.py records stdin
cat > "$T/fake-input" <<EOF
#!/bin/sh
cat > "$T/input.req"; echo x >> "$T/input.n"
exit \$(cat "$T/input.rc" 2>/dev/null || echo 0)
EOF
chmod +x "$T/fake-input"
now_iso() { date -u -d "@$(( $(date +%s) - ${1:-0} ))" +%Y-%m-%dT%H:%M:%S+00:00; }
fresh() { printf '\377\330\377F' > "$L/live.jpg"; echo "{\"url\": \"https://a.example/login\", \"time\": \"$(now_iso "${1:-0}")\"}" > "$L/live.json"; }
H="Origin: http://127.0.0.1:$TP"
bp() { sleep 0.25; curl -s -o "$T/bp.out" -w '%{http_code}' -H "$H" -H "${3:-Content-Type: application/json}" -d "$2" "$U/api/browser-$1"; }
ni() { wc -l < "$T/input.n" 2>/dev/null || echo 0; }
fresh; FT=$(now_iso)
r=$(bp tap "{\"fx\":0.25,\"fy\":0.5,\"url\":\"https://a.example/login\",\"ft\":\"$FT\",\"token\":\"$TOK\"}")
check "BT1 tap: 200, one JSON request on stdin with the app-seen address, audited (#187)" '[ "$r" = 200 ] && python3 -c "import json,sys; d=json.load(open(sys.argv[1])); assert d==dict(do=\"tap\",fx=0.25,fy=0.5,url=\"https://a.example/login\",addr=\"127.0.0.1\"), d" "$T/input.req" && tail -1 "$A" | grep -q "\"action\": \"browser tap\""'
n0=$(ni); B="{\"key\":\"Enter\",\"token\":\"$TOK\"}"
r1=$(sleep 0.25; curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "$B" "$U/api/browser-keys")
r2=$(bp keys "$B" "Content-Type: text/plain")
r3=$(sleep 0.25; curl -s -o /dev/null -w '%{http_code}' -H "Origin: http://evil.example" -H 'Content-Type: application/json' -d "$B" "$U/api/browser-keys")
r4=$(bp keys "{\"key\":\"Enter\",\"token\":\"bad\"}")
check "BT2 no Origin, wrong type, other origin, bad token: 403, nothing ran (#187)" '[ "$r1$r2$r3$r4" = 403403403403 ] && [ "$(ni)" = "$n0" ]'
res=""; for rc in 2 3 4 7; do echo $rc > "$T/input.rc"; res="$res $(bp keys "$B")"; done; rm -f "$T/input.rc"
check "BT3 exit codes: 2->400 3->403 4->409 other->502 (#187)" '[ "$res" = " 400 403 409 502" ] && grep -q "\"action\": \"browser keys 409\"" "$A"'
n0=$(ni); r1=$(bp tap "{\"fx\":0.5,\"fy\":0.5,\"url\":\"u\",\"ft\":\"$(now_iso 10)\",\"token\":\"$TOK\"}")
m1=$(cat "$T/bp.out"); r2=$(bp tap "{\"fx\":0.5,\"fy\":0.5,\"url\":\"u\",\"token\":\"$TOK\"}")
check "BT4 tap on a frame >3 s older than the newest, or no frame time: 409 look again, not run (#187)" '[ "$r1$r2" = 409409 ] && [[ "$m1" == *"Look again"* ]] && [ "$(ni)" = "$n0" ]'
SEC=S3cr3t-sentinel-APP
r1=$(bp keys "{\"text\":\"$SEC\",\"token\":\"$TOK\"}")
check "BT5 text sent on stdin only; never in audit, app log or reply (#187)" '[ "$r1" = 200 ] && grep -q "$SEC" "$T/input.req" && ! grep -q "$SEC" "$A" "$T/log" "$T/bp.out"'
n0=$(ni); L5=$(python3 -c "print('x'*501)")
r1=$(bp keys "{\"text\":\"$L5\",\"token\":\"$TOK\"}"); r2=$(bp keys "{\"text\":\"\",\"token\":\"$TOK\"}"); r3=$(bp keys "{\"text\":5,\"token\":\"$TOK\"}")
check "BT6 text 501 chars, empty or not a string: 400, not run (#187)" '[ "$r1$r2$r3" = 400400400 ] && [ "$(ni)" = "$n0" ]'
fresh 60; touch -d "-60 seconds" "$L/live.jpg"; n0=$(ni); r1=$(bp keys "$B"); m1=$(cat "$T/bp.out"); fresh
check "BT7 browser off: 409, not run (#187)" '[ "$r1" = 409 ] && [[ "$m1" == *"Browser off"* ]] && [ "$(ni)" = "$n0" ]'
# #891: BT8 calls browser_input with fixed clock values, so a slow
# runner cannot stretch the gap (it flaked over HTTP on busy CI).
# The handler passes the code through unchanged (BT3).
gap() { fresh; (cd "$T" && COMMS_INPUT_GAP=$1 COMMS_LIVE_DIR=$L STATE_DIR=$T/u3 COMMS_REPO=o/r GH=$T/gh python3 -I -c "
import importlib.util,sys; ds=sys.argv[1:]; sys.argv=['x']
sp=importlib.util.spec_from_file_location('m','$S'); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
k=lambda t: m.browser_input('keys',{'key':'Enter'},'10.8.0.2',now=t)[0]
print(m.INPUT_GAP, *[k(1e9+d) for d in map(float,ds)])" "${@:2}" 2>&1); }
o1=$(gap 3 0 0.5 3.1); o2=$(gap "" 0 0.1 0.35)
bad=""; for v in abc 0 -1 nan inf; do bad="$bad$(gap "$v" 0 | grep -c 'COMMS_INPUT_GAP must be a number > 0')"; done
check "BT8 gap 3 s: 0.5 s later 429, 3.1 s later 200; default 0.2 s; bad COMMS_INPUT_GAP refused (#187, #891)" '[ "$o1" = "3.0 200 429 200" ] && [ "$o2" = "0.2 200 429 200" ] && [ "$bad" = 11111 ]'
out=$(cd "$T" && COMMS_LIVE_DIR=$L STATE_DIR=$T/u2 COMMS_REPO=o/r GH=$T/gh COMMS_INPUT_CMD="sleep 3" python3 -I -c "
import importlib.util,sys; sys.argv=['x']
sp=importlib.util.spec_from_file_location('m','$S'); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
m.INPUT_TIMEOUT=0.3
assert m.browser_input('keys',{'key':'Enter'},'10.8.0.2')[0]==504
assert not m.INPUT_LOCK.locked()
m.INPUT_LOCK.acquire(); assert m.browser_input('keys',{'key':'Enter'},'10.8.0.2',now=1e10)==(409,'busy'); m.INPUT_LOCK.release()
m.INPUT_CMD=['/nonexistent/x']; assert m.browser_input('keys',{'key':'Enter'},'10.8.0.2',now=2e10)[0]==502
print('ok')" 2>&1)
check "BT9 timeout 504 frees the lock; busy 409; missing command 502 (#187)" '[ "$out" = ok ]'
# #234: recents (viewed + named in chat), on the server, 10 a page
RF=$T/st/recent-issues.json; rm -f "$RF"
rn() { curl -s "$U/api/recent" | python3 -c "import json,sys; d=json.load(sys.stdin); print(' '.join(str(i['n'])+i['kind'][0] for i in d['items']), d['more'], d['total'])"; }
curl -s -o /dev/null $U/api/issue/2; curl -s -o /dev/null $U/api/issue/5
out=$(rn)
check "RE1 opening an issue records it as viewed, newest first; private file (#234)" '[ "$out" = "5v 2v False 2" ] && [ "$(stat -c %a "$RF")" = 600 ] && grep -q "\"title\": \"two qs\"" "$RF"'
# backdated mtime: a rewrite would set it to now (an inode number can be reused)
touch -d 2001-01-01 "$RF"; curl -s -o /dev/null $U/api/issue/5; curl -s -o /dev/null "$U/api/issue/5?show=15"
out=$(stat -c %Y "$RF")
check "RE2 live 5 s re-read of the open issue: file not rewritten (#234)" '[ "$out" = "$(date -d 2001-01-01 +%s)" ]'
curl -s -o /dev/null $U/api/issue/2; i1=$(stat -c %Y "$RF")
check "RE3 order change: file rewritten, no .tmp left (#234)" '[ "$i1" -gt "$(date -d 2001-01-02 +%s)" ] && [ ! -e "$RF.tmp" ] && [ "$(rn)" = "2v 5v False 2" ]'
ch '{"text":"ROUTE about #12 and #5, not acme/x#7","token":"'"$TOK"'"}' > /dev/null
out=$(rn)
check "RE4 chat turn: every #N (question, answer, ROUTE tag) as discussed, deduped, owner/repo#N skipped (#234)" '[ "$out" = "12d 5d 80d 2v False 4" ]'
out=$(STATE_DIR=$T/rcm COMMS_REPO=o/r GH=$T/gh python3 -I -c "
import importlib.util,json,os,sys; sys.argv=['x']
sp=importlib.util.spec_from_file_location('m','$S'); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
for n in range(1,131): m.record_recent([n],'viewed','t%d'%n)
r=m.recent_load(); assert len(r)==100 and r[0]['n']==130 and r[-1]['n']==31, (len(r),r[0],r[-1])
m.record_recent([50],'discussed'); r=m.recent_load()
assert len(r)==100 and r[0]=={'n':50,'kind':'discussed','at':r[0]['at'],'title':'t50'} and [x['n'] for x in r].count(50)==1, r[0]
p=[m.recent_page(k) for k in range(11)]
assert [len(x['items']) for x in p]==[10]*10+[0], [len(x['items']) for x in p]
assert [x['more'] for x in p]==[True]*9+[False]*2 and p[0]['total']==100
assert sum([[i['n'] for i in x['items']] for x in p],[])==[x['n'] for x in r]
open(m.recent_path(),'w').write('{bad'); assert m.recent_load()==[]
m.record_recent([3],'viewed'); assert [x['n'] for x in m.recent_load()]==[3]
m.LIST_CACHE['issues']=[{'number':3,'title':'from list'}]; assert m.recent_page(0)['items'][0]['title']=='from list'
os.remove(m.recent_path()); os.mkdir(m.recent_path()+'.tmp'); import io,contextlib; e=io.StringIO()
with contextlib.redirect_stderr(e): m.record_recent([9],'viewed')  # write fails: logged, no raise
assert 'recents not saved' in e.getvalue(), e.getvalue()
print('ok')" 2>&1)
check "RE5 cap 100 (oldest dropped), dedupe moves to top, 10 pages of 10 then empty, bad file -> empty, title from list cache, failed write does not raise (#234)" '[ "$out" = ok ]'
pg=$(curl -s $U/); js=$(curl -s $U/app.js); cs=$(curl -s $U/app.css)
check "RE6 clock button: real button, accessible name, inline SVG, before Unread only, ASCII only (#234)" '[[ "$pg" == *"<div id=\"ubar\"><button id=\"recent\" type=\"button\" aria-pressed=\"false\" aria-label=\"Recent issues\""*"<svg "*"<circle "*"</svg><span class=\"ulb\">Recent</span></button><button id=\"upd\""* ]] && ! printf %s "$pg$js$cs" | LC_ALL=C grep -q "[^[:print:][:space:]]"'
check "RE7 CSS: 44 px tap targets; recents view hides the list (#234)" '[[ "$cs" == *"#recent,#upd{min-width:44px;min-height:44px;"* && "$cs" == *"#recl button{display:block;width:100%;min-height:44px;"* && "$cs" == *"body.rec #nowl,body.rec #pins,body.rec #list,body.rec #unone{display:none!important}"* ]]'
check "RE8 JS: pages from api/recent, next on scroll, stops at 100, empty text, title tap leaves recents (#234)" '[[ "$js" == *"fetch(\"api/recent?page=\"+p)"* && "$js" == *"RMORE=!!d.more&&RP*10<100"* && "$js" == *"addEventListener(\"scroll\",recmore,{passive:true})"* && "$js" == *"No recent issues yet."* && "$js" == *"&&!recon()&&!updon();if(recon())recset(false)"* ]]'
# #233: Updates feed (outbox replies since the user cleared them)
mkdir -p "$T/fd/st"; cat > "$T/fd/t.py" <<'PY'
import importlib.util,json,os,sqlite3,sys
sp=importlib.util.spec_from_file_location('m',sys.argv[1]); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
db=sqlite3.connect(m.SEC_DB); db.execute("create table outbox(id integer primary key,issue int,body text,repo text,sent_at text)")
q=lambda *r: (db.execute("insert into outbox values(?,?,?,?,?)",r),db.commit())
q(1,7,'[claude] old','o/r','t1')
assert m.feed_items()['items']==[]  # first open: baseline, old replies hidden
assert json.load(open(m.feed_path()))=={'base':1,'read':{}}
assert oct(os.stat(m.feed_path()).st_mode)[-3:]=='600'
q(2,7,'[claude] Shipped x','o/r','t2'); q(3,8,'[claude] Which?\n<!-- ask: a|b -->','o/r','t3')
q(4,7,'[claude] Verify: tap it','o/r','t4'); q(5,9,'[claude] fyi','o/r',None); q(6,9,'[claude] other','x/y','t6')
m.LIST_CACHE['issues']=[{'number':7,'title':'seven'}]
it=m.feed_items()['items']
assert [(c['n'],c['group'],c['count'],c['id']) for c in it]==[(8,'needs-decision',1,3),(7,'ready-to-test',2,4)], it
assert it[1]['title']=='seven' and it[1]['line']=='Verify: tap it' and it[0]['line']=='Which?', it
m.feed_read([{'n':7,'id':4}]); assert [c['n'] for c in m.feed_items()['items']]==[8]
m.feed_read([{'n':7,'id':2}]); assert [(c['n'],c['count']) for c in m.feed_items()['items']]==[(8,1),(7,1)]  # Undo
open(m.feed_path(),'w').write('{bad'); assert m.feed_items()['items']==[]  # bad file: new baseline
assert [m.feed_first_line('[L%d] Brief: x' % k) for k in (1, 2)]==['Brief: x']*2  # #267
assert m.feed_first_line('[router] Queued for claude2')=='Queued for claude2'  # #276
assert all(m.is_claude(b) for b in ('[claude] x', '[L2] x', '[router] x', '<!-- ask: a -->[router] x'))  # #276
assert not any(m.is_claude(b) for b in ('x', '[user1] x', '[L3] x'))  # #276
assert all(m.is_claude(f'[L3 claude{n}] x') for n in range(2, 10))  # #299
assert all(m.is_claude(b) for b in ('[L2 support] x', '[L4 router] x', '[L1 secretary] x', '<!-- ask: a -->[L2 dispatch] x'))  # #421
assert not any(m.is_claude(b) for b in ('[L2 Support] x', '[L5 x] x', '[L3 a;b] x', '[L4] x'))  # #421
assert m.feed_first_line('[L2 dispatch] Brief: x')=='Brief: x' and m.feed_first_line('[L4 router] Hi')=='Hi'  # #421
print('ok')
PY
out=$(STATE_DIR=$T/fd/st SECRETARY_DB=$T/fd/st/s.db COMMS_REPO=o/r python3 -I "$T/fd/t.py" "$S" 2>&1)
check "UF1 feed: baseline on first open, private file, groups + order, sent only, this repo, title, clear, Undo, bad file (#233)" '[ "$out" = ok ]'
fj=$(curl -s $U/api/feed)
check "UF2 GET api/feed: JSON with items and the 4 groups (#233)" '[[ "$fj" == *"\"groups\": [\"needs-approval\", \"needs-decision\", \"ready-to-test\", \"shipped\", \"fyi\"]"* ]]'
b1=$(apost feedread "{\"marks\":[{\"n\":7,\"id\":4}]}"); b2=$(apost feedread "{\"marks\":[{\"n\":true,\"id\":4}],\"token\":\"$TOK\"}"); b3=$(apost feedread "{\"marks\":[],\"token\":\"$TOK\"}")
check "UF3 feedread: token needed; bool or empty marks -> 400 (#233)" '[ "$b1" = 403 ] && [ "$b2" = 400 ] && [ "$b3" = 400 ]'
b4=$(apost feedread "{\"marks\":[{\"n\":7,\"id\":4}],\"token\":\"$TOK\"}")
check "UF4 feedread ok: 200, audit line per issue (#233)" '[ "$b4" = 200 ] && tail -1 "$A" | grep -q "\"action\": \"feedread\", \"n\": 7"'
check "UF5 Updates page: bell beside the clock, one shared rule, Open+Done buttons, save after 5 s with keepalive, Undo sends nothing (#233)" 'P=$(curl -s $U/); J=$(curl -s $U/app.js); C=$(curl -s $U/app.css); [[ "$P" == *"<button id=\"upd\""*"<button id=\"unread\""* && "$C" == *"#recent,#upd{min-width:44px"* && "$P" == *"id=\"utoast\" role=\"status\""* && "$J" == *"setTimeout(updflush,5000)"* && "$J" == *"keepalive:true"* && "$J" == *"\"Open #\"+i.n"* ]] && ! grep -o "uundo\").onclick=function(){[^}]*}" <<<"$J" | grep -q fetch'
# #233 step 3: Haiku card lines, cached, budget
cat > "$T/fd/s.py" <<'PY'
import importlib.util,json,os,sqlite3,sys
sp=importlib.util.spec_from_file_location('m',sys.argv[1]); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
R=os.environ["CL_RUNS"]; runs=lambda: len(open(R).read().split()) if os.path.exists(R) else 0
db=sqlite3.connect(m.SEC_DB); db.execute("create table outbox(id integer primary key,issue int,body text,repo text,sent_at text)")
q=lambda *r: (db.execute("insert into outbox values(?,?,?,?,?)",r),db.commit())
q(1,7,'old','o/r','t'); m.feed_items()  # baseline 1
q(2,7,'[claude] Built it','o/r','t'); q(3,7,'[claude] Pick a or b','o/r','t'); q(4,9,'[claude] BADSUM x','o/r','t')
c,r=m.feed_summarize(7,3); assert (c,r)==(200,{'line':'Asks you: a or b','group':'needs-decision'}),(c,r)  # ASCII only
a=json.load(open(os.environ["CL_ARGS"]))['argv']; p=a[a.index('-p')+1]
assert a[a.index('--tools')+1]=='' and a[a.index('--model')+1]=='haiku' and '--restricted' in a, a
assert 'Built it' in p and 'Pick a or b' in p and 'old' not in p.split('<replies>')[1], p  # only new replies, as data
assert m.feed_summarize(7,3)==(200,r) and runs()==1  # cached: no second run
it={c['n']:c for c in m.feed_items()['items']}; assert it[7]['sum'] and it[7]['line']=='Asks you: a or b' and it[7]['group']=='needs-decision' and not it[9]['sum'], it
assert m.feed_summarize(7,2)[0]==404 and m.feed_summarize(8,3)[0]==404 and runs()==1  # not the card's last reply
assert m.feed_summarize(9,4)[0]==502 and runs()==2 and '9:4' not in m.sum_state()['sum']  # bad output: not cached, still counted
os.environ['FEED_SUMMARY_BUDGET']='2'; assert m.feed_summarize(9,4)[0]==429 and runs()==2  # budget used: no run
assert oct(os.stat(m.sum_path()).st_mode)[-3:]=='600'
st=m.sum_state(); st['sum']['7:3']['group']='needs-you'; json.dump(st,open(m.sum_path(),'w'))  # #740: stale group
it={c['n']:c for c in m.feed_items()['items']}; assert it[7]['group']=='fyi' and it[7]['line']=='Asks you: a or b', it
print('ok')
PY
mkdir -p "$T/fs/st"; out=$(CL_RUNS=$T/fs/runs STATE_DIR=$T/fs/st SECRETARY_DB=$T/fs/st/s.db COMMS_REPO=o/r python3 -I "$T/fd/s.py" "$S" 2>&1)
check "UF6 card lines: Haiku with no tools, new replies only, ASCII, cached (1 run), 404 not last, bad -> 502 uncached, budget -> 429, private file (#233)" '[ "$out" = ok ]'
b5=$(apost feedsum "{\"n\":7,\"id\":3}"); b6=$(apost feedsum "{\"n\":true,\"id\":3,\"token\":\"$TOK\"}")
check "UF7 api/feedsum: token needed, bad card 400; page asks one card at a time, stops on 429 (#233)" '[ "$b5" = 403 ] && [ "$b6" = 400 ] && J=$(curl -s $U/app.js) && [[ "$J" == *"fetch(\"api/feedsum\""* && "$J" == *"if(r.status==429)throw 0"* && "$J" == *"i.sum=true;updsum(its)"* ]]'

# #250 Stop all: token, tool args, status, chat block, UI
b1=$(apost stop-all '{}'); sleep 0.3
check "SA1 api/stop-all and api/resume: 403 without token, nothing run" '[ "$b1" = 403 ] && [ "$(apost resume "{}")" = 403 ] && [ ! -e "$T/stop.log" ]'
b2=$(apost stop-all "{\"token\":\"$TOK\"}"); for _ in $(seq 100); do [ "$(wc -l < "$T/stop.log" 2>/dev/null)" = 1 ] && break; sleep 0.1; done; b3=$(apost resume "{\"token\":\"$TOK\"}"); for _ in $(seq 100); do [ "$(wc -l < "$T/stop.log" 2>/dev/null)" = 2 ] && break; sleep 0.1; done  # poll: the tool runs async, a fixed sleep flaked under 3 parallel runs
check "SA2 with token: 202, tool run as --by LOGIN (#851), then --resume --by LOGIN" '[ "$b2" = 202 ] && [ "$b3" = 202 ] && [ "$(cat "$T/stop.log")" = "$(printf -- "--by user1\n--resume --by user1")" ]'
echo '{"state":"ship finishing","detail":"waiting"}' > "$T/st/stop-all.status"; : > "$T/st/STOP-ALL"
out=$(curl -s $U/api/status); b4=$(apost chat "{\"token\":\"$TOK\",\"text\":\"hi\"}")
check "SA3 switch on: status says PAUSED first, stop.on + state; chat 503" 'echo "$out" | python3 -c "import json,sys;d=json.load(sys.stdin);s=d[\"stop\"];assert d[\"lines\"][0].startswith(\"PAUSED since \") and s[\"on\"] and s[\"state\"]==\"ship finishing\" and len(s[\"since\"])==5" && [ "$b4" = 503 ]'
echo '{"state":"stopped","detail":"x","hosts":["vps2.example: stopped 2","vps3.example: unreachable",7]}' > "$T/st/stop-all.status"; out=$(curl -s $U/api/status)
check "SA7 remote host lines passed through, as strings (#470)" 'echo "$out" | python3 -c "import json,sys;d=json.load(sys.stdin);assert d[\"stop\"][\"hosts\"]==[\"vps2.example: stopped 2\",\"vps3.example: unreachable\",\"7\"]"'
J=$(curl -s $U/app.js); C=$(curl -s $U/app.css)
check "SA8 UI: one line per host while paused, problems white on the red token (#470)" '[[ "$J" == *"if(on)(st.hosts||[]).forEach(function(h){sp.appendChild(el(\"span\",/: stopped [0-9]+\$/.test(h)?\"hl\":\"hl bad\",h))})"* && "$C" == *"#stopbar .hl.bad{padding:0 .3em;border-radius:var(--r-s);background:var(--stop);color:var(--on-accent)"* ]]'
rm -f "$T/st/STOP-ALL" "$T/st/stop-all.status"; out=$(curl -s $U/api/status)
check "SA4 switch off: no PAUSED line, stop.on false" 'echo "$out" | python3 -c "import json,sys;d=json.load(sys.stdin);assert not d[\"stop\"][\"on\"] and not any(\"PAUSED\" in l for l in d[\"lines\"])"'
check "SA6 Stop all slot (in the status details) sits above the search bar, bar is filled into it, not into #cstat (#322)" 'curl -s $U/ | grep -q "<div id=\"stopslot\"></div></div><div id=\"sbar\">" && J=$(curl -s $U/app.js) && [[ "$J" == *"var SS=\$(\"stopslot\");SS.textContent=\"\";var ac=A&&alarmchip(A);if(T)stopbar(SS,d.stop,ac);"* ]]'
J=$(curl -s $U/app.js); C=$(curl -s $U/app.css)
check "SA5 UI: Stop asks first, tap does not fold, busy text at once, red from one var (7.5:1)" '[[ "$J" == *"if(!on&&!confirm(\"Stop every Claude now?\"))return;k.disabled=true;k.classList.add(\"busy\")"* && "$J" == *"k.onclick=function(e){e.stopPropagation()"* && "$J" == *"JSON.stringify([B,d.stop,P,A])"* && "$C" == *"background:var(--stop)"* ]] && [ "$(grep -o "#a32020" <<<"$C" | wc -l)" = 1 ]'

# #330 Stop on a Claude's row: token, name check, tool args, state, UI
rm -f "$T/stop.log"; mkdir -p "$T/st/status"; now=$(date +%s)
printf '{"name":"claude","time":%s,"text":"Busy"}' "$now" > "$T/st/status/claude.json"
printf '{"name":"claude9","time":%s,"text":"Busy"}' "$now" > "$T/st/status/claude9.json"
o1=$(apost stop-one '{"name":"claude9"}'); sleep 0.3
check "SO1 api/stop-one without token: 403, nothing run" '[ "$o1" = 403 ] && [ ! -e "$T/stop.log" ]'
o2=$(apost stop-one "{\"token\":\"$TOK\",\"name\":\"ghost;x\"}"); o3=$(apost resume-one "{\"token\":\"$TOK\"}"); sleep 0.3
check "SO2 unknown or missing name: 404, nothing run" '[ "$o2" = 404 ] && [ "$o3" = 404 ] && [ ! -e "$T/stop.log" ]'
# #1548: the tool runs detached (Popen); wait for each line, so a
# loaded box (2 parallel runs) neither misses one nor swaps the order
o4=$(apost stop-one "{\"token\":\"$TOK\",\"name\":\"claude9\"}"); for _ in $(seq 100); do [ "$(wc -l < "$T/stop.log" 2>/dev/null)" = 1 ] && break; sleep 0.1; done
o5=$(apost resume-one "{\"token\":\"$TOK\",\"name\":\"claude9\"}"); for _ in $(seq 100); do [ "$(wc -l < "$T/stop.log" 2>/dev/null)" = 2 ] && break; sleep 0.1; done
check "SO3 with token: 202, tool run --only NAME, then --only NAME --resume, audited" '[ "$o4" = 202 ] && [ "$o5" = 202 ] && [ "$(cat "$T/stop.log")" = "$(printf -- "--only claude9 --by user1\n--only claude9 --resume --by user1")" ] && tail -n 2 "$A" | grep -q "stop-one claude9"'
mkdir -p "$T/st/STOP-ONE"; : > "$T/st/STOP-ONE/claude9"; echo '{"state":"stopped","detail":"x"}' > "$T/st/STOP-ONE/claude9.status"
out=$(curl -s $U/api/status); w8=$(apost wake "{\"token\":\"$TOK\",\"name\":\"claude9\"}")
check "SO4 STOP-ONE file: status stop.one has the name and its state; STOP-ALL stays off; wake 503" 'echo "$out" | python3 -c "import json,sys;s=json.load(sys.stdin)[\"stop\"];assert not s[\"on\"] and list(s[\"one\"])==[\"claude9\"] and s[\"one\"][\"claude9\"][\"state\"]==\"stopped\"" && [ "$w8" = 503 ]'
# #851: who and when, from the switch file (by user, by tool, old record)
printf '2026-12-16 14:31:00 CST by user1\n' > "$T/st/STOP-ONE/claude9"; printf '2026-12-16 14:31:00 CST by manager\n' > "$T/st/STOP-ONE/claude3"
printf '2026-12-16 14:31:00 CST by phone\n' > "$T/st/STOP-ONE/claude4"; : > "$T/st/STOP-ONE/claude5"
touch -d '2026-12-16 20:31:00 UTC' "$T/st/STOP-ONE"/claude[3459]
out=$(curl -s $U/api/status)
check "SO6 stop.one by/when (#851): login, tool name, old 'phone' and empty record -> by empty; Central short time" 'echo "$out" | python3 -c "import json,sys;o=json.load(sys.stdin)[\"stop\"][\"one\"];g=lambda n:(o[n][\"by\"],o[n][\"when\"]);assert g(\"claude9\")==(\"user1\",\"Dec 16 2:31 PM\"),o;assert g(\"claude3\")==(\"manager\",\"Dec 16 2:31 PM\"),o;assert g(\"claude4\")==(\"\",\"Dec 16 2:31 PM\"),o;assert g(\"claude5\")==(\"\",\"Dec 16 2:31 PM\"),o"'
printf '2026-12-16 14:31:00 CST by user1\n' > "$T/st/STOP-ALL"; touch -d '2026-12-16 20:31:00 UTC' "$T/st/STOP-ALL"
out=$(curl -s $U/api/status); J=$(curl -s $U/app.js)
check "SO7 stop bar (#851): stop.by/when from the STOP-ALL file; bar text 'Stopped by NAME at TIME', old record keeps 'Paused since'" 'echo "$out" | python3 -c "import json,sys;s=json.load(sys.stdin)[\"stop\"];assert (s[\"by\"],s[\"when\"])==(\"user1\",\"Dec 16 2:31 PM\"),s" && [[ "$J" == *"\"Stopped \"+(st.by?\"by \"+st.by+\" \":\"\")+\"at \"+(st.when||st.since)"* && "$J" == *"\"Paused since \"+st.since"* ]]'
rm -f "$T/st/STOP-ALL"
rm -rf "$T/st/STOP-ONE" "$T/st/status/claude9.json"
J=$(curl -s $U/app.js); C=$(curl -s $U/app.css)
check "SO5 UI: pause button asks first, busy at once, stopped row shows Resume, hidden under Stop all, 44 px, red from var, bars inset like Material pause (#644)" '[[ "$J" == *"if(!on&&!confirm(\"Stop \"+(n==\"claude\"?\"Manager\":n)+\" now?\"))return;k.disabled=true;k.classList.add(\"busy\")"* && "$J" == *"fetch(on?\"api/resume-one\":\"api/stop-one\""* && "$J" == *": stopped \"+(one.by?\"by \"+one.by+\" \":\"\")+\"at \"+(one.when||one.since)"* && "$J" == *"if(T&&!d.stop.on)c.firstChild.insertBefore(rowstop"* && "$C" == *"#cstat .rsb{float:right;margin:-.3em 0 -.3em .1em;min-width:44px;min-height:44px;"*"width:1.7em;height:1.7em;"*"background:linear-gradient(90deg,transparent 25%,var(--on-accent) 25% 41.7%,transparent 41.7% 58.3%,var(--on-accent) 58.3% 75%,transparent 75%) center/100% 58.3% no-repeat var(--stop)}"* ]]'

# #313 Wake button: idle only, 1 per min per Claude, audited, manager request file
mkdir -p "$T/st/status" "$T/st2"; now=$(date +%s); WR=$T/st/wake-request
printf '{"name":"claude","time":%s,"text":"Busy"}' "$now" > "$T/st/status/claude.json"
printf '{"name":"claude2","time":%s,"text":"x"}' $((now-3600)) > "$T/st2/claude2.json"
w1=$(apost wake '{"name":"claude2"}'); sleep 0.3
check "WK1 api/wake without token: 403, nothing run" '[ "$w1" = 403 ] && [ ! -e "$T/wake.log" ]'
w2=$(apost wake "{\"token\":\"$TOK\",\"name\":\"claude\"}"); w3=$(apost wake "{\"token\":\"$TOK\",\"name\":\"ghost\"}"); sleep 0.3
check "WK2 busy Claude 409, unknown name 404, nothing run" '[ "$w2" = 409 ] && [ "$w3" = 404 ] && [ ! -e "$T/wake.log" ]'
w4=$(apost wake "{\"token\":\"$TOK\",\"name\":\"claude2\"}"); sleep 0.3
check "WK3 idle worker: 202, wake unit started (mock), no manager request, audited" '[ "$w4" = 202 ] && [ "$(cat "$T/wake.log")" = "wake --no-block" ] && [ ! -e "$WR" ] && tail -n 1 "$A" | grep -q "\"action\": \"wake claude2\""'
w5=$(apost wake "{\"token\":\"$TOK\",\"name\":\"claude2\"}"); sleep 0.3
check "WK4 second tap within a minute: 429, unit started once, audited with code" '[ "$w5" = 429 ] && [ "$(wc -l < "$T/wake.log")" = 1 ] && tail -n 1 "$A" | grep -q "wake claude2 429"'
printf '{"name":"claude","time":%s,"text":"Busy"}' $((now-3600)) > "$T/st/status/claude.json"
w6=$(apost wake "{\"token\":\"$TOK\",\"name\":\"claude\"}"); sleep 0.3
check "WK5 idle manager: 202, wake-request written for the wake script, unit started" '[ "$w6" = 202 ] && grep -q "\"name\": \"claude\"" "$WR" && [ "$(wc -l < "$T/wake.log")" = 2 ]'
: > "$T/st/STOP-ALL"; printf '{"name":"claude3","time":%s,"text":"x"}' $((now-3600)) > "$T/st2/claude3.json"
w7=$(apost wake "{\"token\":\"$TOK\",\"name\":\"claude3\"}"); rm -f "$T/st/STOP-ALL"
check "WK6 Stop all on: 503, nothing run" '[ "$w7" = 503 ] && [ "$(wc -l < "$T/wake.log")" = 2 ]'
printf '{"name":"claude","time":%s,"text":"Busy"}' "$now" > "$T/st/status/claude.json"
at=$(date -d @"$now" +%H:%M); out=$(curl -s $U/api/status); J=$(curl -s $U/app.js); C=$(curl -s $U/app.css)
check "WK7 header: last activity time on every block; Wake on idle rows only, busy at once, 44 px, no raw color" 'echo "$out" | python3 -c "import json,sys;b={x[\"name\"]:x for x in json.load(sys.stdin)[\"blocks\"]};assert b[\"claude\"][\"at\"]==\"$at\" and b[\"claude2\"][\"at\"]==b[\"claude2\"][\"idle\"]" && [[ "$J" == *"else if(b.idle){r(nm+(b.standby?\": P0 standby, idle since \":\": idle since \")+b.idle+(b.why?\" (\"+b.why+\")\":\"\"));if(T){c.lastChild.appendChild(b.wake?el(\"span\",\"wkr\",b.wake):wakeb(b.name))"* && "$J" == *"else{if(b.at)nm+=\" (\"+b.at+\")\""* && "$J" == *"set(\"Waking...\",true);k.classList.add(\"busy\")"* && "$J" == *"fetch(\"api/wake\""* && "$C" == *"#cstat .wkb{float:right;margin-left:.5em;min-height:44px"* ]]'
