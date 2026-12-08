#!/usr/bin/env python3
"""serve-comms-app.py: phone todo list for the comms repo's GitHub issues
(#74, plan wiki/plans/comms-web-app.md).

List = open issues, most important first; red dot = waiting for the user.
Tap = newest 5 comments + answer buttons + text box. Answers go straight
to the GitHub API (via `gh`, which holds the token) as the user.

Listens ONLY on the WireGuard address (default 10.66.66.1:8080).
Env: COMMS_REPO=OWNER/REPO (required), BIND, PORT, GH, STATE_DIR.
"""
import html, http.server, json, os, re, secrets, subprocess, sys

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


def gh(*args):
    r = subprocess.run([GH, "api", *args], capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip()[:200])
    return json.loads(r.stdout or "null")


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
<body data-token="{token}"><h1>Claude todo</h1><ul id="list"></ul>
<div id="modal" hidden><div id="box"><div id="head"><button id="close">x</button>
<h2 id="title"></h2><a id="gh" target="_blank" rel="noopener">view more in GitHub</a></div><div id="comments"></div><div id="ask"></div>
<textarea id="text" rows="3" placeholder="Type an answer"></textarea>
<button id="send">Send</button><p id="msg"></p></div><div id="picker" hidden></div></div>
<script src="app.js"></script></body></html>"""

CSS = """body{font:17px/1.4 sans-serif;margin:0;padding:.5em}h1{font-size:1.2em}
ul{list-style:none;padding:0}li{padding:.8em .4em;border-bottom:1px solid #ddd;display:flex;gap:.5em}
.dot{width:.7em;height:.7em;border-radius:50%;background:#d33;flex:none;margin-top:.35em}
.nodot{width:.7em;flex:none}#modal{position:fixed;inset:0;background:#0006}
#box{background:#fff;position:absolute;inset:4% 3%;overflow:auto;padding:0 .8em .8em;border-radius:8px}
#head{position:sticky;top:0;background:#fff;padding:.6em 0;border-bottom:1px solid #ddd;z-index:1}
#head h2{font-size:1.05em;margin:.2em 0}#close{float:right;font-size:1.2em;padding:.2em .7em}
.c{white-space:pre-wrap;border-bottom:1px solid #eee;padding:.5em 0}.claude{background:#f4f7ff}
small{color:#666;display:block}#ask button{font-size:1.1em;margin:.3em;padding:.7em 1em;border:0;border-radius:6px;color:#fff;background:#36c}
.re button{border:1px solid #ddd;background:#fff;border-radius:12px;margin:.3em .2em 0 0;padding:.15em .45em;font-size:.95em}
.re .on{background:#e6efff;border-color:#9bb}.re .pick{filter:grayscale(1);opacity:.45;border:0}
#picker{position:fixed;left:50%;top:40%;transform:translate(-50%,-50%);background:#fff;border-radius:10px;
padding:.5em;box-shadow:0 4px 20px #0005;z-index:2;white-space:nowrap}#picker button{font-size:1.5em;border:0;background:none;padding:.2em}
#picker .pclose{font-size:1em;color:#888}#ask .yes{background:#2a2}#ask .no{background:#c33}textarea{width:100%;font-size:1em}
#send{padding:.6em 1.2em}#close{float:right}"""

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
 var R=el("div","re");RE.forEach(function(r){var k=c.re[r[0]];if(!k)return;
 var b=el("button","on",r[1]+" "+k);b.onclick=function(){react(c.id,r[0])};R.appendChild(b)});
 var s=el("button","pick","\u{1F642}");s.title="add reaction";s.onclick=function(){pick(c.id)};R.appendChild(s);
 x.appendChild(R);C.appendChild(x)});
 var A=$("ask");A.textContent="";d.ask.forEach(function(a){var low=a.toLowerCase();
 var b=el("button",low=="yes"?"yes":low=="no"?"no":"",a);b.onclick=function(){send(a)};A.appendChild(b)});
 $("modal").hidden=false;C.lastChild.scrollIntoView()})}
var RE=[["+1","\u{1F44D}"],["-1","\u{1F44E}"],["laugh","\u{1F604}"],["hooray","\u{1F389}"],
 ["confused","\u{1F615}"],["heart","\u{2764}\u{FE0F}"],["rocket","\u{1F680}"],["eyes","\u{1F440}"]];
function pick(id){var P=$("picker");P.textContent="";RE.forEach(function(r){
 var b=el("button","",r[1]);b.onclick=function(){P.hidden=true;react(id,r[0])};P.appendChild(b)});
 var x=el("button","pclose","x");x.onclick=function(){P.hidden=true};P.appendChild(x);P.hidden=false}
function react(id,what){$("msg").textContent="sending...";
 fetch("api/react",{method:"POST",headers:{"Content-Type":"application/json"},
 body:JSON.stringify({n:cur,id:id,content:what,token:T})}).then(function(r){
 $("msg").textContent=r.ok?"":"failed ("+r.status+")";if(r.ok)open_(cur)})}
function send(text){if(!text.trim())return;$("msg").textContent="sending...";
 fetch("api/reply",{method:"POST",headers:{"Content-Type":"application/json"},
 body:JSON.stringify({n:cur,text:text,token:T})}).then(function(r){
 $("msg").textContent=r.ok?"sent":"failed ("+r.status+")";if(r.ok){$("text").value="";setTimeout(function(){open_(cur);load()},800)}})}
$("send").onclick=function(){send($("text").value)};
$("close").onclick=function(){$("modal").hidden=true;load()};
load()})();"""


class H(http.server.BaseHTTPRequestHandler):
    server_version = "comms-app"

    def out(self, code, body, ctype="application/json"):
        b = body.encode() if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype + "; charset=utf-8")
        self.send_header("Content-Security-Policy", CSP)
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
            if p == "/app.css":
                return self.out(200, CSS, "text/css")
            if p == "/api/list":
                return self.out(200, json.dumps(issue_list()))
            m = re.fullmatch(r"/api/issue/(\d+)", p)
            if m:
                return self.out(200, json.dumps(issue(int(m.group(1)))))
        except RuntimeError as e:
            return self.out(502, json.dumps({"error": str(e)}))
        self.out(404, '{"error":"not found"}')

    def do_POST(self):
        if self.path not in ("/api/reply", "/api/react"):
            return self.out(404, '{"error":"not found"}')
        origin, host = self.headers.get("Origin", ""), self.headers.get("Host", "")
        if origin and origin.split("://")[-1] != host:
            return self.out(403, '{"error":"origin"}')
        try:
            n = int(self.headers.get("Content-Length", "0"))
            d = json.loads(self.rfile.read(min(n, 20000)) or b"{}")
        except ValueError:
            return self.out(400, '{"error":"bad json"}')
        if not secrets.compare_digest(str(d.get("token", "")), TOKEN):
            return self.out(403, '{"error":"token"}')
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
