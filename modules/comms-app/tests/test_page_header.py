#!/usr/bin/env python3
"""test_page_header.py: every page uses the one shared header (#3913).

1. Starts serve-comms-app.py on a free port (fake gh, temp STATE_DIR),
   fetches each converted page and checks its header is exactly
   page_header(NAME, back) output, and no page has a theme button (#4776).
2. Renders a tiny wiki and checks the top bar holds page_header output.
3. Guard: no '<h1' or '<header' in serve-comms-app.py or
   render-wiki-as-html.py, except the wiki's article title
   (<h1 class="title">, the page's own name, not a header).
4. List, case and chat pages (#3913 part 2): / and /chat hold
   page_header(icons=...) output; a case opens in #modal on /, under
   that same header (there is no separate case route).
Run: python3 -I test_page_header.py ; exit 1 on any failure.
"""
import atexit, os, re, shutil, socket, subprocess, sys, tempfile, time
import urllib.request

H = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(H, "..")
SRC = os.path.join(APP, "serve-comms-app.py")
WIKI = os.path.join(APP, "..", "wiki-viewer", "render-wiki-as-html.py")
sys.path.insert(0, APP)
import page_header as _ph  # noqa: E402
from page_header import page_header  # noqa: E402
import importlib.util  # noqa: E402
_sp = importlib.util.spec_from_file_location("srv", SRC)
_srv = importlib.util.module_from_spec(_sp)
_sp.loader.exec_module(_srv)

BACK = ("./", "< todos")
PAGES = {"/sketch": "Sketch", "/stats": "Your time", "/live": "Browser live",
         "/alerts": "Alerts", "/agents": "Agents", "/scores": "Scores",
         "/hub-status": "Hub status", "/activity": "Activity",
         "/schedule": "Schedule"}
# Constants allowed to write their own header: none left (#3913).
WAITING = {}
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def guard():
    src = open(SRC, encoding="utf-8").read()
    left = dict.fromkeys(WAITING, 0)
    bad = []
    cur = None
    for line in src.splitlines():
        m = re.match(r"([A-Z_]+) = ", line)
        if m:
            cur = m.group(1)
        n = len(re.findall(r"<h1|<header", line))
        if n and cur in left:
            left[cur] += n
        elif n:
            bad.append(line[:80])
    check("guard: no hand-written <h1/<header in serve-comms-app.py "
          "outside WAITING " + repr(bad[:3]), not bad and left == WAITING)
    w = open(WIKI, encoding="utf-8").read()
    w = w.replace('<h1 class="title">', "")
    check("guard: no hand-written <h1/<header in render-wiki-as-html.py",
          not re.search(r"<h1|<header", w))


guard()
d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
gh = os.path.join(d, "gh")
with open(gh, "w") as f:
    f.write("#!/bin/sh\necho '[]'\n")
os.chmod(gh, 0o755)
s = socket.socket()
s.bind(("127.0.0.1", 0))
port = s.getsockname()[1]
s.close()
env = dict(os.environ, GH=gh, STATE_DIR=os.path.join(d, "st"),
           COMMS_REPO="o/r", BIND="127.0.0.1", PORT=str(port),
           COMMS_PEOPLE="127.0.0.1=user1",
           COMMS_LIVE_DIR=os.path.join(d, "live"))
p = subprocess.Popen([sys.executable, "-I", SRC], env=env,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
U = "http://127.0.0.1:%d" % port


def get(path):
    for _ in range(50):
        try:
            return urllib.request.urlopen(U + path, timeout=10).read().decode()
        except urllib.error.HTTPError as e:
            return "HTTP %d" % e.code
        except OSError:
            time.sleep(0.3)
    return ""


try:
    for path, name in PAGES.items():
        body = get(path)
        hdr = page_header(name, back=BACK)
        check(f"{path}: header equals page_header({name!r})",
              hdr in body and body.count("<h1") == 1)
    body = body_list = get("/")
    hdr = page_header(icons=_ph.LIST_ICONS, links=True)
    check("/ (list): header equals page_header(icons=LIST_ICONS, "
          "links=True)", hdr in body and body.count("<h1") == 1)
    # #4776: no page has a theme button; the list's Settings switch is
    # the one theme control.
    check("/ (list): no theme button", 'id="theme"' not in body)
    i = body.find('id="modal"')
    check("case: #modal on / sits after the shared header",
          i > body.find(hdr) >= 0 and 'id="p0bar"' in hdr)
    body = get("/chat")
    hdr = page_header("Receptionist", icons=_srv.CHAT_ICONS,
                      wrap="chathdr", after=_srv.CHAT_HDR_AFTER)
    check("/chat: header equals page_header('Receptionist', ...)",
          hdr in body and body.count("<h1") == 1
          and body.count("<header") == 1)
    js = get("/help.js")
    check("help.js has no theme button code (#4776)",
          'getElementById("theme")' not in js)
    for path in list(PAGES) + ["/chat"]:
        check(f"{path}: no theme button (#4776)",
              'id="theme"' not in get(path))
    # #4811: the list's status row and chat icon come from page_header
    check("/ (list): USAGE_ROW from page_header (#4811)",
          body_list.count(_ph.USAGE_ROW) == 1)
    check("app.js starts with page_header.TOP_JS (#4811)",
          get("/app.js").startswith(_ph.TOP_JS))
    check("help.js chat icon is page_header.CHAT_SVG (#4811)",
          _ph.CHAT_SVG in js)
    css = get("/app.css")
    check("app.css has the header CSS", "#apphdr" in css)
    # #384: the list row is nowrap, but a shown P0 bar must wrap to its
    # own row, or it sits off-screen (CI: Cancel "outside of the viewport").
    nw = css.find("body.list #apphdr{flex-wrap:nowrap}")
    pw = css.find("body.list #apphdr:has(#p0bar:not([hidden])){flex-wrap:wrap}")
    check("app.css: a shown P0 bar wraps the list header (#384)",
          nw >= 0 and pw > nw)
    # #3978: one dark palette, from page_header.DARK_CSS
    import page_header as _ph
    check("app.css: dark palette is page_header.DARK_CSS, once",
          css.count(_ph.DARK_CSS) == 1 and "@DARKVARS@" not in css
          and _ph.DARK_CSS.startswith("body.dark{--bg:"))
finally:
    p.terminate()
    p.wait(10)

w = os.path.join(d, "w")
o = os.path.join(d, "o")
os.makedirs(os.path.join(w, "plans"))
open(os.path.join(w, "README.md"), "w").write("# R\n\n[a](a.md)\n")
open(os.path.join(w, "a.md"), "w").write("# A\n\nhi\n")
open(os.path.join(w, "plans", "b.md"), "w").write("# B\n\nhi\n")
try:
    import markdown  # noqa: F401  the wiki renderer's one dependency
except ImportError:
    # run-local-tests (Ubuntu) has no python3-markdown; the wiki-viewer
    # job (AlmaLinux, distro package) checks the header in its test 22.
    print("SKIP  wiki checks: python markdown not installed")
    WIKI_FILES = ()
else:
    WIKI_FILES = (("a.html", "../"), ("plans/b.html", "../../"))
r = subprocess.run([sys.executable, WIKI, w, o], capture_output=True,
                   text=True) if WIKI_FILES else None
for f, home in WIKI_FILES:
    try:
        t = open(os.path.join(o, f), encoding="utf-8").read()
    except OSError:
        t = r.stderr
    check(f"wiki {f}: top bar holds page_header('Wiki', home={home!r})",
          '<div id="topbar">' + page_header("Wiki", home=home, icons=_ph.LIST_ICONS, links=True) in t)
    check(f"wiki {f}: same top block as the list (refresh, +, P0 bar) (#4796)",
          all(x in t for x in ('id="refresh"', 'id="new"', 'id="p0bar"')))
    # #4811: the wiki top block is the list's: same header, same row
    check(f"wiki {f}: header + status row match the list (#4811)",
          (page_header("Wiki", home=home, icons=_ph.LIST_ICONS, links=True)
           + _ph.USAGE_ROW) in t)
    check(f"wiki {f}: no theme button (#4776)", 'id="theme"' not in t)
    check(f"wiki {f}: loads header.js (#4805)",
          '<script src="' + home[3:] + 'header.js"></script></body>' in t)

if WIKI_FILES:
    # #4805: the refresh and + wiring. No JS engine runs here, so read
    # the shipped header.js: every id it uses must exist in the header,
    # and each click must do the one thing the user expects.
    hj = open(os.path.join(o, "header.js"), encoding="utf-8").read()
    check("header.js is page_header.HEADER_JS, not a copy (#4805)",
          hj == _ph.HEADER_JS)
    check("wiki.js has no refresh/+ wiring left (one home, #4805)",
          "refresh" not in open(os.path.join(o, "wiki.js")).read())
    # #4811: the wiring runs in a browser in
    # test_wiki_header_behavior.py; here only the shared parts.
    check("header.js carries page_header.TOP_JS (#4811)",
          _ph.TOP_JS in hj and _ph.CHAT_SVG in hj)
    # theme.js sets what wiki.css reads (was only grepped, #4805)
    tj = open(os.path.join(o, "theme.js")).read()
    css = open(os.path.join(o, "wiki.css")).read()
    vals = set(re.findall(r'if \(m === "(\w+)"', tj) + re.findall(r'\|\| m === "(\w+)"', tj))
    sets = re.findall(r'setAttribute\("data-theme", m\)', tj)
    check("theme.js sets data-theme to dark or light " + repr(vals),
          vals == {"dark", "light"} and len(sets) == 1
          and 'getItem("mode")' in tj)
    check("wiki.css styles both values theme.js can set",
          ":root[data-theme=dark]" in css and ":root:not([data-theme=light])" in css)

print(f"failed {fails}")
sys.exit(1 if fails else 0)
