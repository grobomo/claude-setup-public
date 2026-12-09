#!/usr/bin/env python3
"""serve-comms-app.py: phone todo list for the comms repo's GitHub issues
(#74, plan wiki/plans/comms-web-app.md).

List = open issues, most important first; red dot = waiting for the user.
Tap = newest 5 comments + answer buttons + text box. Answers go straight
to the GitHub API (via `gh`, which holds the token) as the user.

Listens ONLY on the WireGuard address (default 10.66.66.1:8080).
/sketch (#80): finger drawing; Send commits the PNG to SKETCH_REPO
(private) under images/ and queues a local secretary item with its link.

Env: COMMS_REPO=OWNER/REPO (required), BIND, PORT, GH, STATE_DIR,
SKETCH_REPO=OWNER/REPO (private; unset = sketch Send refused), SECRETARY.
"""
import base64, html, http.server, time, json, os, re, secrets, subprocess, sys

REPO = os.environ.get("COMMS_REPO", "")
BIND = os.environ.get("BIND", "10.66.66.1")
PORT = int(os.environ.get("PORT", "8080"))
GH = os.environ.get("GH", "gh")
STATE = os.environ.get("STATE_DIR", os.path.expanduser("~/.local/state/claude-setup"))
TOKEN = secrets.token_urlsafe(24)
ORDER = {"Now": 0, "Waiting on user": 1, "Next": 2, "Inbox": 3}
# GitHub's reaction names (docs.github.com/en/rest/reactions)
REACTIONS = ("+1", "-1", "laugh", "hooray", "confused", "heart", "rocket", "eyes")
ASK = re.compile(r"<!--\s*ask:\s*(.*?)\s*-->", re.S)
CSP = "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; base-uri 'none'"
# #69 c: private copy of the wiki (static HTML from modules/wiki-viewer),
# only reachable where this app is (the WireGuard address).
WIKI = os.environ.get("WIKI_HTML", os.path.expanduser("~/.local/share/claude-setup/wiki-html"))
WIKI_CSP = "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; base-uri 'none'"
SKETCH_REPO = os.environ.get("SKETCH_REPO", "")
SECRETARY = os.environ.get("SECRETARY", os.path.expanduser("~/claude-setup/tools/secretary"))
# GitHub's contents API returns the base64 "content" only for files up
# to 1 MB (docs.github.com/en/rest/repos/contents), so Claude can fetch it.
SKETCH_MAX = 1_000_000                  # decoded PNG bytes
SKETCH_BODY_MAX = 1_400_000             # request: base64 (4/3) + JSON
WIKI_TYPES = {".html": "text/html", ".css": "text/css", ".js": "text/javascript",
              ".svg": "image/svg+xml", ".png": "image/png", ".txt": "text/plain"}


def wiki_file(rel):
    """Path of a file inside WIKI for the URL part after /wiki/, or None
    (no escaping the folder: .., symlinks out, odd types)."""
    import urllib.parse
    rel = urllib.parse.unquote(rel)
    if rel == "" or rel.endswith("/"):
        rel += "index.html"
    root = os.path.realpath(WIKI)
    full = os.path.realpath(os.path.join(root, rel))
    if not full.startswith(root + os.sep) or not os.path.isfile(full):
        return None
    return full if os.path.splitext(full)[1] in WIKI_TYPES else None


def gh(*args):
    r = subprocess.run([GH, "api", *args], capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip()[:200])
    return json.loads(r.stdout or "null")


def gh_put_json(path, data):
    """PUT with the JSON body on stdin: a base64 image is far over Linux's
    128 KiB limit for ONE command-line argument (MAX_ARG_STRLEN)."""
    r = subprocess.run([GH, "api", "-X", "PUT", path, "--input", "-"], input=json.dumps(data),
                       capture_output=True, text=True, timeout=120)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip()[:200])
    return json.loads(r.stdout or "null")


def save_sketch(b64, note):
    """Commit the PNG to SKETCH_REPO/images/ and queue a secretary item.
    Returns (http code, message)."""
    if b64.startswith("data:image/png;base64,"):
        b64 = b64[len("data:image/png;base64,"):]
    try:
        raw = base64.b64decode(b64, validate=True)
    except ValueError:
        return 400, "not base64"
    if not raw.startswith(b"\x89PNG\r\n\x1a\n"):
        return 400, "not a PNG"
    if len(raw) > SKETCH_MAX:
        return 413, "too big"
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", SKETCH_REPO):
        return 503, "SKETCH_REPO not set"
    name = "images/sketch-%s-%s.png" % (time.strftime("%Y%m%d-%H%M%S"), secrets.token_hex(2))
    r = gh_put_json(f"repos/{SKETCH_REPO}/contents/{name}",
                    {"message": "sketch from the web app (#80)",
                     "content": base64.b64encode(raw).decode()})
    url = ((r or {}).get("content") or {}).get("html_url") or name
    note = " ".join(note.split())[:500]
    body = (f"The user drew a sketch in the web app.\nImage: {url}\n"
            f"Note: {note or '(none)'}\nGet it (gh api mangles raw binary; use the "
            f"base64 field):\n  gh api repos/{SKETCH_REPO}/contents/{name} -q .content"
            f" | base64 -d > SCRATCH/sketch.png\nthen Read it, and act on it or ask on "
            f"the right issue.")
    q = subprocess.run([SECRETARY, "add-local", "sketch",
                        "sketch" + (": " + note[:80] if note else " from the web app"), body],
                       capture_output=True, text=True, timeout=30)
    if q.returncode != 0:
        raise RuntimeError("saved to " + url + " but not queued: " + q.stderr.strip()[:150])
    return 200, url


def board():
    """{number: status} from the board snapshot ("#N [Status] title")."""
    out = {}
    try:
        for line in open(os.path.join(STATE, "board-snapshot.txt"), encoding="utf-8"):
            m = re.match(r"#(\d+) \[([^\]]+)\]", line)
            if m:
                out[int(m.group(1))] = m.group(2)
    except OSError:
        pass
    return out


def prio(labels):
    for lb in labels:
        m = re.fullmatch(r"P([0-4])", lb.get("name", ""))
        if m:
            return int(m.group(1))
    return 2


def open_asks():
    """{issue number: True/False}: does the issue's NEWEST comment (among
    the repo's 100 newest) carry Claude's question marker? One API call.
    (#76: a card outside 'Waiting on user' can still hold a question.)"""
    out = {}
    for c in gh(f"repos/{REPO}/issues/comments?sort=created&direction=desc&per_page=100"):
        n = int(c.get("issue_url", "").rsplit("/", 1)[-1] or 0)
        if n and n not in out:
            b = c.get("body") or ""
            out[n] = b.startswith("[claude]") and bool(ASK.search(b))
    return out


def project_labels():
    """The repo's project:NAME labels (#79: the new-issue form offers these)."""
    return sorted(l["name"] for l in gh(f"repos/{REPO}/labels?per_page=100")
                  if l.get("name", "").startswith("project:"))


def issue_list():
    st = board()
    asks = open_asks()
    rows = []
    for i in gh(f"repos/{REPO}/issues?state=open&per_page=100"):
        if "pull_request" in i:
            continue
        s = st.get(i["number"], "")
        rows.append({"n": i["number"], "title": i["title"], "status": s,
                     "dot": asks.get(i["number"], s == "Waiting on user"),
                     "k": (ORDER.get(s, 4), prio(i.get("labels", []))),
                     "u": i["updated_at"]})
    rows.sort(key=lambda r: r["u"], reverse=True)          # newest activity first ...
    rows.sort(key=lambda r: r["k"])                        # ... within column, then P
    return [{k: r[k] for k in ("n", "title", "status", "dot")} for r in rows]


def issue(n):
    i = gh(f"repos/{REPO}/issues/{n}")
    cs = gh(f"repos/{REPO}/issues/{n}/comments?per_page=100")
    re_ = lambda x: {k: (x.get("reactions") or {}).get(k, 0) for k in REACTIONS}
    items = [{"who": "user", "at": i["created_at"], "body": i.get("body") or "",
              "id": "body", "re": re_(i)}]
    items += [{"who": "claude" if (c.get("body") or "").startswith("[claude]") else "user",
               "at": c["created_at"], "body": c.get("body") or "",
               "id": c.get("id"), "re": re_(c)} for c in cs]
    last = items[-5:]
    ask = []
    if last and last[-1]["who"] == "claude":
        m = ASK.search(last[-1]["body"])
        if m:
            ask = [a.strip() for a in m.group(1).split("|") if a.strip()][:6]
    for c in last:
        c["body"] = ASK.sub("", c["body"]).strip()
    return {"n": n, "title": i["title"], "url": i["html_url"], "comments": last, "ask": ask}


PAGE = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="{csp}">
<title>Claude todo</title><link rel="stylesheet" href="app.css"></head>
<body data-token="{token}" class="dark"><h1>Claude todo <a id="wikilink" href="wiki/">wiki</a> <a id="sketchlink" href="sketch">sketch</a><button id="new" title="New issue">+</button><button id="mode" class="sw" title="Dark / light"></button></h1>
<div id="newmodal" hidden><div id="newbox"><div id="nhead"><button id="newclose">x</button><h2>New issue</h2></div>
<input id="ntitle" placeholder="Title" maxlength="200"><textarea id="nbody" rows="8" placeholder="Details (optional)"></textarea>
<label>Priority <select id="nprio"><option>P0</option><option>P1</option><option selected>P2</option><option>P3</option><option>P4</option></select></label>
<label id="nprojl">Project <select id="nproj"></select></label><button id="ncreate">Create issue</button><p id="nmsg"></p></div></div><ul id="list"></ul>
<div id="modal" hidden><div id="box"><div id="head"><button id="close">x</button>
<h2 id="title"></h2><a id="gh" target="_blank" rel="noopener">view more in GitHub</a></div><div id="comments"></div><div id="ask"></div>
<textarea id="text" rows="3" placeholder="Type an answer"></textarea>
<button id="send">Send</button><p id="msg"></p></div></div>
<script src="app.js"></script></body></html>"""

CSS = """body{--bg:#fff;--fg:#111;--muted:#666;--line:#ddd;--card:#fff;--claude:#f4f7ff;--chipon:#e6efff}
body.dark{--bg:#15171a;--fg:#e4e6ea;--muted:#9aa0a8;--line:#33373d;--card:#1d2024;--claude:#1f2733;--chipon:#2a3a52}
html,body{overflow-x:hidden;max-width:100%;touch-action:pan-y}
body{font:17px/1.4 sans-serif;margin:0;padding:.5em;background:var(--bg);color:var(--fg)}
body.lock{overflow:hidden;position:fixed;width:100%}a{color:#6a9fe0}
h1{font-size:1.2em;position:relative;padding-right:5.5em}#wikilink,#sketchlink{font-size:.7em;margin-left:.5em}
#new{position:absolute;right:2.9em;top:-.15em;font-size:1.6em;line-height:1;background:none;border:0;color:inherit;padding:0 .2em}
.sw{position:absolute;right:0;top:.05em;width:2.6em;height:1.4em;border-radius:.7em;border:1px solid var(--line);background:var(--card);padding:0}
.sw::after{content:"\\2600";position:absolute;left:.1em;top:.05em;width:1.2em;height:1.2em;line-height:1.2em;font-size:.8em;
border-radius:50%;background:var(--line);transition:left .2s}body.dark .sw::after{content:"\\263E";left:1.55em}
ul{list-style:none;padding:0}li{padding:.8em .4em;border-bottom:1px solid var(--line);display:flex;gap:.5em}
.dot{width:.7em;height:.7em;border-radius:50%;background:#d33;flex:none;margin-top:.35em}.nodot{width:.7em;flex:none}
#modal,#newmodal{position:fixed;inset:0;background:#0008}
#box,#newbox{background:var(--card);position:absolute;inset:4% 3%;overflow-y:auto;overflow-x:hidden;overscroll-behavior:contain;
padding:0 .8em .8em;border-radius:8px}
#head,#nhead{position:sticky;top:0;background:var(--card);padding:.6em 0;border-bottom:1px solid var(--line);z-index:1}
#head h2,#nhead h2{font-size:1.05em;margin:.2em 0}#close,#newclose{float:right;font-size:1.2em;padding:.2em .7em}
input,textarea,select,#close,#newclose{background:var(--card);color:var(--fg);border:1px solid var(--line);border-radius:4px}
#newbox input,#newbox textarea,#newbox select{width:100%;font-size:1em;margin:.3em 0;padding:.5em;box-sizing:border-box}
#newbox label{display:block;margin:.4em 0}textarea{width:100%;font-size:1em;box-sizing:border-box}
.c{white-space:pre-wrap;overflow-wrap:anywhere;border-bottom:1px solid var(--line);padding:.5em 0}.claude{background:var(--claude)}
small{color:var(--muted);display:block}
#ask button,#send,#ncreate,.brk{display:block;width:100%;font-size:1.1em;margin:.4em 0;padding:1em;border:0;border-radius:6px;
color:#fff;background:#2f4f7f;box-sizing:border-box}#ncreate{background:#2e5e34}
#ask .yes{background:#2e5e34}#ask .no,.brk{background:#6e1f2b}#ask .mid{background:#a8862a}
.brk{display:flex;align-items:center;gap:.5em;padding:.5em .8em}.brk span{flex:none}
.brk input{flex:1;min-width:0;font-size:1em;padding:.5em;border:0;border-radius:4px;background:#fff;color:#111}
.brk button{flex:none;font-size:1.1em;padding:.3em .7em;border:0;border-radius:4px;background:#fff;color:#6e1f2b}
.re button{border:1px solid var(--line);background:var(--card);color:var(--fg);border-radius:12px;margin:.3em .2em 0 0;
padding:.15em .45em;font-size:.95em}.re .on{background:var(--chipon);border-color:#9bb}
#tools{display:flex;flex-wrap:wrap;gap:.35em;align-items:center;margin:.4em 0}
#tools button{font-size:1em;padding:.45em .6em;border:1px solid var(--line);border-radius:6px;background:var(--card);color:var(--fg)}
#tools .sw2{width:2em;height:2em;padding:0}#tools .on{outline:3px solid #6a9fe0}
#pad{display:block;width:100%;height:62vh;background:#fff;border:1px solid var(--line);border-radius:6px;touch-action:none}
#note{width:100%;font-size:1em;padding:.5em;margin:.4em 0;box-sizing:border-box}
#ksend{display:block;width:100%;font-size:1.1em;padding:1em;border:0;border-radius:6px;color:#fff;background:#2f4f7f}"""

JS = r"""(function(){
var T=document.body.dataset.token,cur=0;
function $(i){return document.getElementById(i)}
function el(t,c,x){var e=document.createElement(t);if(c)e.className=c;if(x!=null)e.textContent=x;return e}
function load(){fetch("api/list").then(function(r){return r.json()}).then(function(d){
 var L=$("list");L.textContent="";d.forEach(function(i){var li=el("li");
 li.appendChild(el("span",i.dot?"dot":"nodot"));li.appendChild(el("span","","#"+i.n+" "+i.title));
 li.onclick=function(){open_(i.n)};L.appendChild(li)})})}
function open_(n){cur=n;$("msg").textContent="";$("text").value="";
 fetch("api/issue/"+n).then(function(r){return r.json()}).then(function(d){
 $("gh").href=d.url;var C=$("comments");C.textContent="";$("title").textContent="#"+d.n+" "+d.title;
 d.comments.forEach(function(c){var x=el("div","c "+c.who);x.appendChild(el("small","",c.who+" "+c.at.slice(0,16).replace("T"," ")));
 x.appendChild(document.createTextNode(c.body));
 var R=el("div","re");RE.forEach(function(r){var k=c.re[r[0]];
 var b=el("button",k?"on":"",r[1]+(k?" "+k:""));b.onclick=function(){react(c.id,r[0])};R.appendChild(b)});
 x.appendChild(R);C.appendChild(x)});
 var A=$("ask");A.textContent="";d.ask.forEach(function(a){var low=a.toLowerCase();
 if(tone(low)=="no"){var w=el("div","brk"),i=el("input"),go=el("button","","\u{2192}");i.placeholder="why?";
 w.appendChild(el("span","",a+":"));w.appendChild(i);w.appendChild(go);
 go.onclick=function(){send(a+(i.value.trim()?": "+i.value.trim():""))};
 i.onkeydown=function(e){if(e.key=="Enter"){e.preventDefault();go.onclick()}};A.appendChild(w);return}
 var b=el("button",tone(low),a);b.onclick=function(){send(a)};A.appendChild(b)});
 if($("modal").hidden){Y=window.scrollY;document.body.style.top=-Y+"px"}$("modal").hidden=false;document.body.classList.add("lock");C.lastChild.scrollIntoView()})}
var GOOD=/^(a\) )?(yes|ok|good|done|works|loads|fixed|approve)/,BAD=/^(no|broken|bad|fails|still fails|not now|reject)/;
function tone(t){return GOOD.test(t)?"yes":BAD.test(t)?"no":"mid"}
var RE=[["+1","\u{1F44D}"],["-1","\u{1F44E}"],["laugh","\u{1F604}"],["hooray","\u{1F389}"],
 ["confused","\u{1F615}"],["heart","\u{2764}\u{FE0F}"],["rocket","\u{1F680}"],["eyes","\u{1F440}"]];
function react(id,what){$("msg").textContent="sending...";
 fetch("api/react",{method:"POST",headers:{"Content-Type":"application/json"},
 body:JSON.stringify({n:cur,id:id,content:what,token:T})}).then(function(r){
 $("msg").textContent=r.ok?"":"failed ("+r.status+")";if(r.ok)open_(cur)})}
function send(text){if(!text.trim())return;$("msg").textContent="sending...";
 fetch("api/reply",{method:"POST",headers:{"Content-Type":"application/json"},
 body:JSON.stringify({n:cur,text:text,token:T})}).then(function(r){
 $("msg").textContent=r.ok?"sent":"failed ("+r.status+")";if(r.ok){$("text").value="";setTimeout(function(){open_(cur);load()},800)}})}
$("send").onclick=function(){send($("text").value)};
var M=localStorage.getItem("mode");document.body.classList.toggle("dark",M!="light");
$("mode").onclick=function(){var d=document.body.classList.toggle("dark");localStorage.setItem("mode",d?"dark":"light")};
$("new").onclick=function(){$("nmsg").textContent="";fetch("api/labels").then(function(r){return r.json()}).then(function(L){
 var S=$("nproj");S.textContent="";L.forEach(function(l){S.appendChild(el("option","",l))});
 $("nprojl").hidden=L.length<2;
 if(!$("newmodal").hidden)return;Y=window.scrollY;document.body.style.top=-Y+"px";document.body.classList.add("lock");$("newmodal").hidden=false;$("ntitle").focus()})};
$("newclose").onclick=function(){$("newmodal").hidden=true;document.body.classList.remove("lock");document.body.style.top="";window.scrollTo(0,Y)};
$("ncreate").onclick=function(){if(!$("ntitle").value.trim()){$("nmsg").textContent="title needed";return}$("nmsg").textContent="creating...";
 fetch("api/new",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({title:$("ntitle").value,
 body:$("nbody").value,prio:$("nprio").value,project:$("nproj").value,token:T})}).then(function(r){return r.json().then(function(d){
 if(r.ok){$("nmsg").textContent="created #"+d.n;$("ntitle").value="";$("nbody").value="";load()}else{$("nmsg").textContent="failed: "+(d.error||r.status)}})})};
$("close").onclick=function(){$("modal").hidden=true;document.body.classList.remove("lock");document.body.style.top="";window.scrollTo(0,Y);load()};
var Y=0;
load()})();"""


SKETCH_PAGE = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
<meta http-equiv="Content-Security-Policy" content="{csp}">
<title>Sketch</title><link rel="stylesheet" href="app.css"></head>
<body data-token="{token}" class="dark"><h1>Sketch <a id="wikilink" href="./">back</a></h1>
<div id="tools"><button id="pen1">thin</button><button id="pen2">mid</button><button id="pen3">thick</button>
<button class="sw2" data-c="#111111" title="black"></button><button class="sw2" data-c="#d22b2b" title="red"></button>
<button class="sw2" data-c="#1f5fd1" title="blue"></button><button class="sw2" data-c="#2e8b3a" title="green"></button>
<button class="sw2" data-c="#e0a800" title="yellow"></button><button id="erase">eraser</button>
<button id="undo">undo</button><button id="clear">clear</button></div>
<canvas id="pad"></canvas><input id="note" maxlength="500" placeholder="Note (optional): what is this about?">
<button id="ksend">Send to Claude</button><p id="msg"></p>
<script src="sketch.js"></script></body></html>"""

# Strokes are kept as data, so undo = redraw all but the last one.
SKETCH_JS = r"""(function(){
var T=document.body.dataset.token,C=document.getElementById("pad"),X=C.getContext("2d");
function $(i){return document.getElementById(i)}
var S=[],cur=null,col="#111111",W=[2,6,16],w=6,er=false,R=window.devicePixelRatio||1;
document.body.classList.toggle("dark",localStorage.getItem("mode")!="light");
function size(){C.width=Math.round(C.clientWidth*R);C.height=Math.round(C.clientHeight*R);draw()}
function line(s){X.strokeStyle=s.c;X.lineWidth=s.w*R;X.lineCap=X.lineJoin="round";X.beginPath();
 s.p.forEach(function(q,i){i?X.lineTo(q[0]*R,q[1]*R):X.moveTo(q[0]*R,q[1]*R)});
 if(s.p.length==1)X.lineTo(s.p[0][0]*R+.1,s.p[0][1]*R);X.stroke()}
function draw(){X.fillStyle="#fff";X.fillRect(0,0,C.width,C.height);
 var from=0;S.forEach(function(s,i){if(s=="clear")from=i+1});S.slice(from).forEach(line)}
function pt(e){var b=C.getBoundingClientRect();return[e.clientX-b.left,e.clientY-b.top]}
C.onpointerdown=function(e){C.setPointerCapture(e.pointerId);cur={c:er?"#ffffff":col,w:er?w*3:w,p:[pt(e)]};S.push(cur);line(cur)};
C.onpointermove=function(e){if(!cur)return;cur.p.push(pt(e));line({c:cur.c,w:cur.w,p:cur.p.slice(-2)})};
C.onpointerup=C.onpointercancel=function(){cur=null};
function pick(){["pen1","pen2","pen3"].forEach(function(id,i){$(id).classList.toggle("on",W[i]==w)});
 $("erase").classList.toggle("on",er);
 document.querySelectorAll(".sw2").forEach(function(b){b.classList.toggle("on",!er&&b.dataset.c==col)})}
["pen1","pen2","pen3"].forEach(function(id,i){$(id).onclick=function(){w=W[i];pick()}});
document.querySelectorAll(".sw2").forEach(function(b){b.style.background=b.dataset.c;b.onclick=function(){col=b.dataset.c;er=false;pick()}});
$("erase").onclick=function(){er=!er;pick()};
$("undo").onclick=function(){S.pop();draw()};
$("clear").onclick=function(){if(S.length&&S[S.length-1]!="clear"){S.push("clear");draw()}};
$("ksend").onclick=function(){$("msg").textContent="sending...";$("ksend").disabled=true;
 fetch("api/sketch",{method:"POST",headers:{"Content-Type":"application/json"},
 body:JSON.stringify({png:C.toDataURL("image/png"),note:$("note").value,token:T})}).then(function(r){
 return r.json().then(function(d){$("ksend").disabled=false;
 if(r.ok){$("msg").textContent="sent; Claude will look at it";S=[];$("note").value="";draw()}
 else $("msg").textContent="failed: "+(d.error||r.status)})}).catch(function(){$("ksend").disabled=false;$("msg").textContent="failed: no connection"})};
window.onresize=size;pick();size()})();"""


class H(http.server.BaseHTTPRequestHandler):
    server_version = "comms-app"

    def out(self, code, body, ctype="application/json", csp=None):
        b = body.encode() if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype + "; charset=utf-8")
        self.send_header("Content-Security-Policy", csp or CSP)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_GET(self):
        p = self.path.split("?")[0]
        try:
            if p == "/":
                return self.out(200, PAGE.format(csp=CSP, token=html.escape(TOKEN)), "text/html")
            if p == "/app.js":
                return self.out(200, JS, "text/javascript")
            if p == "/sketch":
                return self.out(200, SKETCH_PAGE.format(csp=CSP, token=html.escape(TOKEN)), "text/html")
            if p == "/sketch.js":
                return self.out(200, SKETCH_JS, "text/javascript")
            if p == "/app.css":
                return self.out(200, CSS, "text/css")
            if p.startswith("/wiki/"):
                f = wiki_file(p[len("/wiki/"):])
                if not f:
                    return self.out(404, "not found", "text/plain")
                with open(f, "rb") as fh:
                    return self.out(200, fh.read(), WIKI_TYPES[os.path.splitext(f)[1]], WIKI_CSP)
            if p == "/api/labels":
                return self.out(200, json.dumps(project_labels()))
            if p == "/api/list":
                return self.out(200, json.dumps(issue_list()))
            m = re.fullmatch(r"/api/issue/(\d+)", p)
            if m:
                return self.out(200, json.dumps(issue(int(m.group(1)))))
        except RuntimeError as e:
            return self.out(502, json.dumps({"error": str(e)}))
        self.out(404, '{"error":"not found"}')

    def do_POST(self):
        if self.path not in ("/api/reply", "/api/react", "/api/new", "/api/sketch"):
            return self.out(404, '{"error":"not found"}')
        origin, host = self.headers.get("Origin", ""), self.headers.get("Host", "")
        if origin and origin.split("://")[-1] != host:
            return self.out(403, '{"error":"origin"}')
        limit = SKETCH_BODY_MAX if self.path == "/api/sketch" else 20000
        try:
            n = int(self.headers.get("Content-Length", "0"))
            if n > limit and self.path == "/api/sketch":
                self.close_connection = True
                return self.out(413, '{"error":"too big"}')
            d = json.loads(self.rfile.read(min(n, limit)) or b"{}")
        except ValueError:
            return self.out(400, '{"error":"bad json"}')
        if not secrets.compare_digest(str(d.get("token", "")), TOKEN):
            return self.out(403, '{"error":"token"}')
        if self.path == "/api/sketch":  # #80 step 1
            try:
                code, msg = save_sketch(str(d.get("png", "")), str(d.get("note", "")))
            except RuntimeError as e:
                return self.out(502, json.dumps({"error": str(e)}))
            return self.out(code, json.dumps({"ok": True, "url": msg} if code == 200 else {"error": msg}))
        if self.path == "/api/new":  # #79: new issue from the app
            title = " ".join(str(d.get("title", "")).split())[:200]
            body, prio, proj = str(d.get("body", ""))[:20000], d.get("prio"), d.get("project")
            try:
                ok_proj = proj in project_labels()
            except RuntimeError as e:
                return self.out(502, json.dumps({"error": str(e)}))
            if not title or prio not in ("P0", "P1", "P2", "P3", "P4") or not ok_proj:
                return self.out(400, '{"error":"title, priority and project needed"}')
            try:
                r = gh("-X", "POST", f"repos/{REPO}/issues", "-f", "title=" + title, "-f", "body=" + body,
                       "-f", "labels[]=" + prio, "-f", "labels[]=" + proj)
            except RuntimeError as e:
                return self.out(502, json.dumps({"error": str(e)}))
            return self.out(200, json.dumps({"ok": True, "n": (r or {}).get("number")}))
        if self.path == "/api/react":  # #69: emoji reaction on a comment
            num, cid, what = d.get("n"), d.get("id"), d.get("content")
            if what not in REACTIONS or not isinstance(num, int) or not (
                    cid == "body" or (isinstance(cid, int) and not isinstance(cid, bool))):
                return self.out(400, '{"error":"bad reaction"}')
            url = (f"repos/{REPO}/issues/{num}/reactions" if cid == "body"
                   else f"repos/{REPO}/issues/comments/{cid}/reactions")
            try:
                gh("-X", "POST", url, "-f", "content=" + what)
            except RuntimeError as e:
                return self.out(502, json.dumps({"error": str(e)}))
            return self.out(200, '{"ok":true}')
        text, num = str(d.get("text", "")).strip(), d.get("n")
        if not text or not isinstance(num, int) or text.startswith("[claude]"):
            return self.out(400, '{"error":"empty"}')
        try:
            gh("-X", "POST", f"repos/{REPO}/issues/{num}/comments", "-f", "body=" + text[:10000])
        except RuntimeError as e:
            return self.out(502, json.dumps({"error": str(e)}))
        self.out(200, '{"ok":true}')

    def log_message(self, fmt, *a):  # no request bodies in logs
        sys.stderr.write("comms-app: %s %s\n" % (self.command, self.path.split("?")[0]))


def main():
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", REPO):
        print("serve-comms-app: set COMMS_REPO=OWNER/REPO", file=sys.stderr)
        return 2
    if BIND in ("0.0.0.0", "::", ""):
        print("serve-comms-app: refusing to listen on all addresses", file=sys.stderr)
        return 2
    try:
        srv = http.server.ThreadingHTTPServer((BIND, PORT), H)
    except OSError as e:
        print(f"serve-comms-app: cannot listen on {BIND}:{PORT} ({e}); is WireGuard up?", file=sys.stderr)
        return 1
    print(f"serve-comms-app: http://{BIND}:{PORT}/", flush=True)
    srv.serve_forever()


if __name__ == "__main__":
    sys.exit(main())
