#!/usr/bin/env python3
"""test_comms_app_request_notes.py: routed requests as chat notes (#4866).

Unit: request_notes.notes() on a temp secretary DB: history order
(sent, given, answer, closed), results (card #N, answered on #N,
dl- key, 'closed, no result'), the late flag. Server: real
serve-comms-app.py on a free port, temp STATE_DIR: GET
/api/chat/requests/SID returns the same; the chat page has the
closed dropdown and the history list.
Run: python3 -I tests/test_comms_app_request_notes.py
"""
import atexit, json, os, shutil, socket, sqlite3, subprocess, sys, tempfile, time
import urllib.request

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
M = os.path.join(R, "modules", "comms-app")
sys.path.insert(0, M)
import request_notes  # noqa: E402

fails = 0


def check(name, ok, got=None):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    fails += 0 if ok else 1


d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
st = os.path.join(d, "st")
os.makedirs(st)
db = sqlite3.connect(os.path.join(st, "secretary.db"))
db.executescript("""
CREATE TABLE items(id INTEGER PRIMARY KEY, gh_key TEXT, kind TEXT, issue INTEGER,
 title TEXT, body TEXT, created TEXT, status TEXT, given_at TEXT, closed_at TEXT, note TEXT);
CREATE TABLE outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER, body TEXT,
 created TEXT, tries INTEGER, last_error TEXT, sent_at TEXT);
INSERT INTO items VALUES(1,'a','chat',NULL,'Fix the login','please fix login',
 '2027-01-01T10:00:00Z','done','2027-01-01T10:05:00Z','2027-01-01T11:00:00Z','filed new card #77');
INSERT INTO items VALUES(2,'b','chat',NULL,'Old wish','x','2027-01-01T08:00:00Z','waiting',NULL,NULL,'');
INSERT INTO items VALUES(3,'c','chat',NULL,'Fresh wish','y','2027-01-01T11:50:00Z','given','2027-01-01T11:55:00Z',NULL,'');
INSERT INTO items VALUES(4,'d','chat',NULL,'Vague','z','2027-01-01T09:00:00Z','done',NULL,'2027-01-01T09:30:00Z','');
INSERT INTO items VALUES(5,'e','chat',NULL,'Decided','w','2027-01-01T09:00:00Z','done',NULL,'2027-01-01T09:30:00Z','see dl-33c0aa1b');
INSERT INTO outbox VALUES(1,1,42,'Done, see card','2027-01-01T10:30:00Z',0,NULL,'2027-01-01T10:31:00Z');
""")
db.commit()
now = time.mktime(time.strptime("2027-01-01T12:00:00", "%Y-%m-%dT%H:%M:%S")) - time.timezone
ns = {n["id"]: n for n in request_notes.notes(db, [1, 2, 3, 4, 5, 9], lambda s, n: s, now)}
h = [e["what"].split(":")[0] for e in ns[1]["history"]]
check("history order sent, given, answer, closed", h == ["Sent", "Given to Claude", "Claude answered on #42", "Closed"])
check("history sent text is the body", ns[1]["history"][0]["what"] == "Sent: please fix login")
check("closed with card: result card #77", not ns[1]["open"] and ns[1]["result"] == "card #77")
check("closed with dl- key: result dl-33c0aa1b", ns[5]["result"] == "dl-33c0aa1b")
check("closed with no note: 'closed, no result'", ns[4]["result"] == "closed, no result")
check("open 4 h: late", ns[2]["open"] and ns[2]["late"])
check("open 10 min: not late", ns[3]["open"] and not ns[3]["late"])
check("missing row: open waiting, no history", ns[9]["open"] and ns[9]["history"] == [])

sid = "12345678-1234-1234-1234-123456789abc"
json.dump({sid: {"items": [1, 2], "issues": [], "last": {}, "events": [], "told": 0}},
          open(os.path.join(st, "chat-watch.json"), "w"))
gh = os.path.join(d, "gh")
with open(gh, "w") as f:
    f.write("#!/bin/sh\necho '{}'\n")
os.chmod(gh, 0o755)
s = socket.socket()
s.bind(("127.0.0.1", 0))
port = s.getsockname()[1]
s.close()
home = os.path.join(d, "home")
os.makedirs(home)
env = dict(os.environ, GH=gh, STATE_DIR=st, COMMS_REPO="o/r", HOME=home,
           BIND="127.0.0.1", PORT=str(port), COMMS_PEOPLE="127.0.0.1=user1",
           COMMS_LIVE_DIR=os.path.join(d, "live"))
env.pop("REPO", None)
env.pop("SECRETARY_DB", None)
p = subprocess.Popen([sys.executable, "-I", os.path.join(M, "serve-comms-app.py")], env=env,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
atexit.register(p.kill)


def get(path):
    for _ in range(60):
        try:
            r = urllib.request.urlopen("http://127.0.0.1:%d%s" % (port, path), timeout=20)
            return r.status, r.read().decode()
        except urllib.error.HTTPError as e:
            return e.code, e.read().decode()
        except OSError:
            time.sleep(0.3)
    return 0, ""


c, t = get("/api/chat/requests/" + sid)
j = json.loads(t) if c == 200 else {}
rq = {x["id"]: x for x in j.get("requests", [])}
check("api 200 with both items", c == 200 and sorted(rq) == [1, 2])
check("api item 1 closed, result card #77, state word", rq.get(1, {}).get("result") == "card #77"
      and rq[1]["state"] == "card #77 filed")
check("api item 2 open and late", rq.get(2, {}).get("open") and rq[2]["late"])
c, t = get("/api/chat/requests/" + "0" * 8 + "-0000-0000-0000-" + "0" * 12)
check("unknown chat: empty list", c == 200 and json.loads(t)["requests"] == [])
c, t = get("/chat")
c2, js = get("/chat.js")
check("chat page has closed dropdown and history list",
      'id="rqclosed"' in t and 'id="ndhist"' in t and "api/chat/requests/" in js)

# Browser part (#4906), only with BASE_URL OUT_DIR (take-screenshots.sh): a 390x844
# phone opens the chat of this thread, taps an open note, sees the modal with the
# real history, closes it, and finds the closed request in the dropdown.
if len(sys.argv) >= 3:
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        print("SKIP browser part: playwright not installed")
        sync_playwright = None
    if sync_playwright:
        with sync_playwright() as pw:
            b = (pw.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
                 else pw.chromium.launch(channel="chrome"))
            ctx = b.new_context(viewport={"width": 390, "height": 844}, locale="en-US")
            ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
            page = ctx.new_page()
            page.goto("http://127.0.0.1:%d/chat?sid=%s" % (port, sid))
            page.wait_for_selector("#notes button.req")
            check("2 requests: open note 'Old wish' shown, dropdown says 1 closed",
                  page.locator("#notes button.req").count() == 1 and page.text_content("#rqcn") == "1",
                  page.text_content("#rqcn"))
            page.screenshot(path=os.path.join(sys.argv[2], "4906-notes-list.png"))
            page.click("#notes button.req")
            check("tap note: modal opens with its title", not page.evaluate("document.getElementById('ndet').hidden")
                  and page.text_content("#ndask") == "Old wish", page.text_content("#ndask"))
            page.screenshot(path=os.path.join(sys.argv[2], "4906-note-modal.png"))
            page.click("#ndx")
            check("x closes the modal", page.evaluate("document.getElementById('ndet').hidden"))
            page.click("#rqclosed summary")
            page.wait_for_selector("#rqcl button")
            check("dropdown lists the closed request with its result",
                  page.locator("#rqcl button").count() == 1 and "Fix the login" in page.text_content("#rqcl")
                  and "card #77" in page.text_content("#rqcl"), page.text_content("#rqcl"))
            page.click("#rqcl button")
            hist = page.locator("#ndhist li").all_inner_texts()
            check("closed request modal shows real history (4 lines, sent first)",
                  page.is_visible("#ndhist") and len(hist) == 4 and "Sent: please fix login" in hist[0] and "Closed" in hist[3], hist)
            page.screenshot(path=os.path.join(sys.argv[2], "4906-closed-history.png"))
            b.close()
print("failed %d" % fails)
sys.exit(1 if fails else 0)
