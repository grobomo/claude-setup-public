#!/usr/bin/env python3
"""Phone page of the social secretary (#191 phase 2).

Plan: wiki/plans/social-secretary.md. A small page over friends.py:
Today list, search, add a note (typed, or dictated with the phone
keyboard's mic). Every route is behind the TOTP login gate of the todo
app (modules/comms-app/login_gate.py). Unlike the todo app the gate is
NOT optional here: without LOGIN_SECRET_FILE the server refuses to start,
because the notes are about third parties.

Environment: NOTES_DIR (git repo with one .md per friend), LOGIN_SECRET_FILE,
STATE_DIR (session file), BIND (default 127.0.0.1), PORT (default 8092),
LOGIN_COOKIE_SECURE=0 for plain http, TOTP_VERIFY (path of totp-verify.py).
"""
import datetime as dt
import html
import http.server
import json
import os
import sys
import urllib.parse
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / "comms-app"))
import friends as F  # noqa: E402
import summarize as S  # noqa: E402
import login_gate  # noqa: E402

MAX_NOTE = 20000
NOTES_DIR = os.environ.get("NOTES_DIR", "")
STATE_DIR = os.environ.get("STATE_DIR", ".")
TODAY_FILE = "today.json"
SECURE = os.environ.get("LOGIN_COOKIE_SECURE", "1") != "0"
CSP = ("default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; "
       "connect-src 'self'; form-action 'self'; base-uri 'none'")
GATE = None


def today_json(fr):
    """The list the daily timer wrote (build-today-list.py), if it is for
    today; else work it out now (timer not installed or not run yet)."""
    today = dt.date.today()
    try:
        saved = json.loads(Path(STATE_DIR, TODAY_FILE).read_text())
        if saved.get("date") == today.isoformat():
            saved["source"] = "timer"
            return saved
    except (OSError, ValueError, AttributeError):
        pass
    out = F.today_payload(fr, today)
    out["source"] = "live"
    return out


def make_gate():
    secret = os.environ.get("LOGIN_SECRET_FILE", "")
    if not secret:
        sys.exit("social-secretary: LOGIN_SECRET_FILE is required (no login = no page)")
    state = os.path.join(os.environ.get("STATE_DIR", "."), "secretary-sessions.json")
    verifier = os.environ.get("TOTP_VERIFY") or str(
        HERE.parent / "security" / "totp" / "totp-verify.py")
    return login_gate.LoginGate(
        secret, state, verifier,
        int(os.environ.get("LOGIN_IDLE_SECS", 30 * 86400)),
        int(os.environ.get("LOGIN_MAX_SECS", 90 * 86400)),
        cookie_name="secretary_session")


PAGE = """<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Friends</title><style>
body{font:1.05rem system-ui,sans-serif;margin:0;padding:.8em;max-width:34em;margin-inline:auto;background:#fff;color:#111}
h1{font-size:1.3rem;margin:.2em 0}h1 a{color:inherit;text-decoration:none;display:inline-block;min-height:44px;line-height:44px}
h2{font-size:1.05rem;margin:.9em 0 .3em}
input,button,textarea{font:inherit;box-sizing:border-box;width:100%;min-height:44px;margin:.3em 0;padding:.3em .6em}
button{background:#0b5cad;color:#fff;border:0;border-radius:6px}button[disabled]{opacity:.6}
.row{display:block;width:100%;text-align:left;background:#eef2f6;color:#111;margin:.25em 0}
.sub{color:#555;font-size:.9rem}.e{color:#b71c1c}
textarea{resize:none;overflow-y:auto}
@media(prefers-color-scheme:dark){body{background:#111;color:#eee}.row{background:#222;color:#eee}.sub{color:#aaa}.e{color:#ff8a80}input,textarea{background:#222;color:#eee;border:1px solid #666}}
</style></head><body>
<h1><a href="/">Friends</a></h1>
<div id="today"><h2>Today</h2><div id="tl"></div></div>
<input id="q" type="search" placeholder="Search friends" aria-label="Search friends" autocomplete="off">
<div id="list"></div>
<div id="one" hidden><button id="back" class="row">Back</button><h2 id="nm"></h2><div id="notes"></div>
<label for="t" class="sub">New note (type, or tap the mic on your keyboard)</label>
<textarea id="t" rows="3"></textarea><button id="save">Save note</button><p id="msg" class="e" role="alert"></p></div>
<p class="sub">Notes stay on this server. Summaries (a later step) will send one friend's notes to Claude.</p>
<script src="/app.js"></script></body></html>"""

APP_JS = r"""
const $=id=>document.getElementById(id);let cur=null;
async function api(p,o){const r=await fetch(p,o);if(r.status===401){location.href='/login';throw 0}
  const j=await r.json();if(!r.ok)throw new Error(j.error||'error');return j}
function row(txt,sub,fn){const b=document.createElement('button');b.className='row';b.append(txt);
  if(sub){const s=document.createElement('div');s.className='sub';s.textContent=sub;b.append(s)}
  b.onclick=fn;return b}
async function today(){const j=await api('/api/today');const d=$('tl');d.replaceChildren();
  for(const x of j.due)d.append(row(x.name,x.overdue?x.overdue+' days overdue':'due today',()=>open(x.id)));
  for(const x of j.dates)d.append(row(x.name,x.label+(x.away?' in '+x.away+' days':' today'),()=>open(x.id)));
  if(!d.children.length)d.textContent='Nobody is due.'}
async function find(){const q=$('q').value;const j=await api('/api/search?q='+encodeURIComponent(q));
  const d=$('list');d.replaceChildren();for(const x of j.friends)d.append(row(x.name,'',()=>open(x.id)));
  $('today').hidden=!!q.trim()}
async function open(id){const j=await api('/api/friend?id='+encodeURIComponent(id));cur=id;
  $('nm').textContent=j.name;const n=$('notes');n.replaceChildren();
  for(const [d,t] of j.notes){const p=document.createElement('p');p.textContent=d+': '+t;n.append(p)}
  for(const e of['today','q','list'])$(e).hidden=true;$('one').hidden=false;$('msg').textContent=''}
function home(){cur=null;$('one').hidden=true;$('q').hidden=false;$('list').hidden=false;$('today').hidden=!!$('q').value.trim()}
$('back').onclick=()=>{home();today();find()};
$('q').oninput=find;
$('t').oninput=()=>{const t=$('t');t.style.height='auto';t.style.height=Math.min(t.scrollHeight,innerHeight*.3)+'px'};
$('save').onclick=async()=>{const b=$('save'),t=$('t');if(!t.value.trim())return;b.disabled=true;b.textContent='Saving...';
  try{await api('/api/note',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({id:cur,text:t.value})});
    t.value='';t.style.height='';await open(cur)}catch(e){$('msg').textContent='Not saved: '+e.message}
  b.disabled=false;b.textContent='Save note'};
today();find();
"""


class H(http.server.BaseHTTPRequestHandler):
    server_version = "social-secretary"

    def log_message(self, *a):
        pass

    def out(self, code, body, ctype="application/json", csp=CSP, cookie=None):
        b = body.encode() if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype + "; charset=utf-8")
        self.send_header("Content-Security-Policy", csp + "; frame-ancestors 'none'")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Cache-Control", "no-store")
        if cookie:
            self.send_header("Set-Cookie", cookie)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def j(self, code, obj):
        self.out(code, json.dumps(obj))

    def redirect(self, loc, cookie=None):
        self.send_response(303)
        self.send_header("Location", loc)
        if cookie:
            self.send_header("Set-Cookie", cookie)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def login_page(self, code=200, msg=""):
        err = '<p class="e" role="alert">%s</p>' % html.escape(msg) if msg else ""
        self.out(code, login_gate.LOGIN_PAGE.replace("@ERR@", err), "text/html",
                 csp=login_gate.LOGIN_CSP)

    def authed(self):
        if GATE.valid(self.headers.get("Cookie")):
            return True
        if self.command == "GET" and "text/html" in self.headers.get("Accept", ""):
            self.redirect("/login")
        else:
            self.j(401, {"error": "login"})
        return False

    def friends(self):
        return F.load_friends(NOTES_DIR)

    def do_GET(self):
        u = urllib.parse.urlsplit(self.path)
        if u.path == "/login":
            return self.login_page()
        if not self.authed():
            return
        qs = urllib.parse.parse_qs(u.query)
        try:
            if u.path == "/":
                return self.out(200, PAGE, "text/html")
            if u.path == "/app.js":
                return self.out(200, APP_JS, "application/javascript")
            fr = self.friends()
            if u.path == "/api/today":
                return self.j(200, today_json(fr))
            if u.path == "/api/search":
                q = qs.get("q", [""])[0][:100]
                return self.j(200, {"friends": [{"id": s, "name": fr[s]["name"]}
                                                for s in F.search(fr, q)]})
            if u.path == "/api/friend":
                s = qs.get("id", [""])[0]
                F.friend_path(NOTES_DIR, s)
                if s not in fr:
                    return self.j(404, {"error": "no such friend"})
                return self.j(200, {"id": s, "name": fr[s]["name"],
                                    "notes": fr[s]["notes"][::-1][:10]})
        except ValueError:
            return self.j(400, {"error": "bad request"})
        self.j(404, {"error": "not found"})

    def do_POST(self):
        if self.path == "/api/login":
            return self.login_post()
        if not self.authed():
            return
        if self.path not in ("/api/note", "/api/summary"):
            return self.j(404, {"error": "not found"})
        origin, host = self.headers.get("Origin", ""), self.headers.get("Host", "")
        if origin and origin.split("://")[-1] != host:
            return self.j(403, {"error": "origin"})
        if self.path == "/api/summary":
            return self.summary_post()
        try:
            n = int(self.headers.get("Content-Length", "0"))
            if not 0 < n <= MAX_NOTE * 4:
                raise ValueError
            body = json.loads(self.rfile.read(n).decode("utf-8"))
            slug, text = body["id"], body["text"]
            if not isinstance(slug, str) or not isinstance(text, str) or len(text) > MAX_NOTE:
                raise ValueError
            p = F.add_note(NOTES_DIR, slug, dt.date.today().isoformat(), text)
        except FileNotFoundError:
            return self.j(404, {"error": "no such friend"})
        except (ValueError, KeyError, TypeError, UnicodeDecodeError):
            return self.j(400, {"error": "bad note"})
        try:
            F.commit_note(NOTES_DIR, p, "note: " + slug)
        except Exception:
            return self.j(500, {"error": "saved, but the commit failed: tell the admin"})
        self.j(200, {"ok": True})

    def summary_post(self):
        try:
            n = int(self.headers.get("Content-Length", "0"))
            if not 0 < n <= 1000:
                raise ValueError
            slug = json.loads(self.rfile.read(n).decode("utf-8"))["id"]
            if not isinstance(slug, str):
                raise ValueError
            code, out = S.summarize(NOTES_DIR, STATE_DIR, slug)
        except FileNotFoundError:
            return self.j(404, {"error": "no such friend"})
        except (ValueError, KeyError, TypeError, UnicodeDecodeError):
            return self.j(400, {"error": "bad request"})
        self.j(code, out)

    def login_post(self):
        origin, host = self.headers.get("Origin", ""), self.headers.get("Host", "")
        if origin and origin.split("://")[-1] != host:
            return self.j(403, {"error": "origin"})
        try:
            n = int(self.headers.get("Content-Length", "0"))
            if not 0 <= n <= 200:
                raise ValueError
            form = urllib.parse.parse_qs(self.rfile.read(n).decode("ascii"))
        except (ValueError, UnicodeDecodeError):
            return self.login_page(400, "Bad request.")
        res, tok = GATE.login("".join(form.get("code", [""])[0].split()))
        if res == "ok":
            return self.redirect("/", GATE.cookie(tok, SECURE))
        if res == "locked":
            return self.login_page(429, "Too many wrong codes. Try again in 15 minutes.")
        if res == "error":
            return self.login_page(503, "Login is not available. Ask the admin.")
        self.login_page(401, "Wrong code.")


def main():
    global GATE
    if not NOTES_DIR or not Path(NOTES_DIR).is_dir():
        sys.exit("social-secretary: NOTES_DIR must be a folder")
    GATE = make_gate()
    srv = http.server.ThreadingHTTPServer(
        (os.environ.get("BIND", "127.0.0.1"), int(os.environ.get("PORT", "8092"))), H)
    srv.serve_forever()


if __name__ == "__main__":
    main()
