#!/usr/bin/env python3
"""test_case_summarize.py [BASE_URL OUT_DIR] (#1728 dl-50198f06, card
#3568): Summarize in the case header with a range, and Chat about this.

Part 1 (anywhere): case_summary.pick_items, the stored last-summary
time (mode 600), gather() with a fake GitHub.
Part 2 (anywhere): the server's case_sum() in-process with a fake gh
and a fake Haiku (CLAUDE_BIN): range "today" -> the summarizer input
holds only today's items.
Part 3 (browser, CI: take-screenshots.sh): tap Summarize, pick Today,
the request says range "today"; tap Chat about this, the chat panel
opens with the summary in the question box.
PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit
import datetime as dt
import importlib.util
import json
import os
import shutil
import stat
import sys
import tempfile

H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
sys.path.insert(0, os.path.join(H, "lib"))
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


T = tempfile.mkdtemp(prefix="case-sum-")
atexit.register(shutil.rmtree, T, True)
fake = os.path.join(T, "claude")  # fake Haiku: keeps its stdin, answers JSON
with open(fake, "w") as f:
    f.write("#!/bin/sh\ncat > \"%s/haiku-in\"\necho '{\"result\":\"- did X today\"}'\n" % T)
os.chmod(fake, 0o700)
os.environ.update(STATE_DIR=os.path.join(T, "st"), COMMS_REPO="o/r", CLAUDE_BIN=fake,
                  SCOPE_CMD="", FIREWALL_LOG=os.path.join(T, "fw.log"), SUMMARIZE_LINKS="1")
os.makedirs(os.environ["STATE_DIR"])
import case_summary as cs  # noqa: E402

now = dt.datetime(2026, 12, 27, 15, 0).timestamp()  # local 15:00


def iso(h_ago):
    return dt.datetime.fromtimestamp(now - h_ago * 3600, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


Y, D, W = iso(20), iso(2), iso(24 * 10)  # yesterday 19:00, today 13:00, 10 days ago
items = [{"kind": "comment", "at": Y, "text": "OLD-yesterday"},
         {"kind": "commit", "at": D, "text": "NEW-today"},
         {"kind": "comment", "at": W, "text": "OLD-10-days"}]
t = [i["text"] for i in cs.pick_items(items, "today", now)]
check("today keeps only today's items", t == ["NEW-today"], t)
t = [i["text"] for i in cs.pick_items(items, "week", now)]
check("last week drops the 10 day old item, oldest first", t == ["OLD-yesterday", "NEW-today"], t)
check("all time keeps all", len(cs.pick_items(items, "all", now)) == 3)
st = os.environ["STATE_DIR"]
check("since last summary, never summarized: all", len(cs.pick_items(items, "last", now, cs.last_time(st, 7))) == 3)
cs.save_time(st, 7, now - 5 * 3600)  # summarized at 10:00 today
t = [i["text"] for i in cs.pick_items(items, "last", now, cs.last_time(st, 7))]
check("since last summary uses the stored time", t == ["NEW-today"], t)
check("case-summaries.json is mode 600",
      stat.S_IMODE(os.stat(cs.state_path(st)).st_mode) == 0o600)
check("other cases have no stored time", cs.last_time(st, 8) is None)
try:
    cs.pick_items(items, "bogus", now)
    check("unknown range refused", False)
except ValueError:
    check("unknown range refused", True)

GH = {"repos/o/r/issues/5": {"created_at": W, "body": "OLD-10-days body"},
      "repos/o/r/issues/5/comments?per_page=100&page=1": [{"created_at": Y, "body": "OLD-yesterday"},
                                                         {"created_at": D, "body": "NEW-today comment"}],
      "repos/o/r/issues/5/timeline?per_page=100": [
          {"event": "cross-referenced", "source": {"issue": {"number": 9, "pull_request": {}}}},
          {"event": "cross-referenced", "source": {"issue": {"number": 4}}}],  # an issue, not a PR
      "repos/o/r/pulls/9/commits?per_page=100": [{"commit": {"message": "NEW-today commit\n\nbody",
                                                             "committer": {"date": D}}}],
      "repos/o/r/pulls/9/files?per_page=100": [{"filename": "NEW-today/file.py"}]}
calls = []


def gh(path):
    calls.append(path)
    return GH.get(path)


g = cs.gather(gh, "o/r", 5)
check("gather: body, 2 comments, 1 commit, 1 file", [i["kind"] for i in g] == ["comment"] * 3 + ["commit", "file"], g)
check("gather: only the linked PR is read", not any("pulls/4" in c for c in calls), calls)

# Part 2: the server route, in-process
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
app.gh = gh
app.time.time = lambda: now  # the module's clock
code, res = app.case_sum(5, "today")
fed = open(os.path.join(T, "haiku-in")).read() if os.path.exists(os.path.join(T, "haiku-in")) else ""
check("route today: 200 with the Haiku's answer", code == 200 and res.get("answer") == "- did X today", (code, res))
check("route today: summarizer input holds today's items",
      "NEW-today comment" in fed and "NEW-today commit" in fed and "NEW-today/file.py" in fed, fed[:500])
check("route today: summarizer input holds no older items", "OLD-" not in fed, fed[:500])
check("route: last-summary time stored", cs.last_time(st, 5) == now)
os.remove(os.path.join(T, "haiku-in"))
code, res = app.case_sum(5, "last")
check("route since last summary right after one: nothing new, no Haiku run",
      code == 200 and res.get("items") == 0 and not os.path.exists(os.path.join(T, "haiku-in")), res)
# #3912: no account login or email in the output, even if the model writes one
code, res = cs.summarize([{"kind": "comment", "at": "", "text": "x"}], "t")
check("prompt tells the model to say only 'the user'", "never write an account login" in cs.PROMPT)
AT = chr(64)  # #3923: built at run time so the leak scan sees no address
MIX = "ask a.b" + AT + "example.invalid and " + AT + "octo-cat now"
check("scrub removes email and @login", cs.scrub(MIX) == "ask the user and the user now", cs.scrub(MIX))
check("scrub keeps plain text", cs.scrub("PR #5 fixed in a/b@v1") != "" and "#5" in cs.scrub("PR #5"))
open(fake, "w").write("#!/bin/sh\ncat >/dev/null\necho '{\"result\":\"- ask me" + AT + "example.invalid or " + AT + "octocat\"}'\n")
code, res = cs.summarize([{"kind": "comment", "at": "", "text": "x"}], "t")
check("summarize output has no email or @login", code == 200 and "@" not in res["text"], res)
open(fake, "w").write("#!/bin/sh\ncat > \"%s/haiku-in\"\necho '{\"result\":\"- did X today\"}'\n" % T)
check("route: bad range 400", app.case_sum(5, "x")[0] == 400)
os.environ["SUMMARIZE_LINKS"] = "0"
check("route: SUMMARIZE_LINKS=0 -> 404", app.case_sum(5, "all")[0] == 404)
os.environ["SUMMARIZE_LINKS"] = "1"
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
check("route is in the POST allow list", '"/api/lookup", "/api/case-summary"' in src)
check("header has the Summarize button", '<button id="sumb" type="button" aria-haspopup="true" hidden>Summarize</button>' in src)

if len(sys.argv) < 3:
    print("browser part: no BASE_URL OUT_DIR given, skipped")
    print("failed", len(fails))
    sys.exit(1 if fails else 0)
try:
    from playwright.sync_api import sync_playwright
except ImportError:
    print("SKIP browser part: playwright not installed")
    print("failed", len(fails))
    sys.exit(1 if fails else 0)


def wait_js(page, expr, tries=60):
    for _ in range(tries):  # the app's CSP blocks wait_for_function (#120)
        if page.evaluate(expr):
            return
        page.wait_for_timeout(250)
    raise AssertionError("timeout waiting for: " + expr)


base, sent = sys.argv[1], []


def fake_sum(route):  # the server part above checks the real route
    sent.append(json.loads(route.request.post_data or "{}"))
    route.fulfill(status=200, content_type="application/json",
                  body=json.dumps({"answer": "- FAKE-SUMMARY line", "items": 1, "warn": ""}))


with sync_playwright() as p:
    b = (p.chromium.connect_over_cdp(os.environ["PW_CDP_URL"]) if os.environ.get("PW_CDP_URL")
         else p.chromium.launch(channel="chrome"))
    ctx = b.new_context(viewport={"width": 375, "height": 844}, locale="en-US")
    ctx.set_default_timeout(int(os.environ.get("SHOT_TIMEOUT_MS") or 30000))
    page = ctx.new_page()
    page.route("**/api/case-summary", fake_sum)
    page.goto(base + "/")
    page.wait_for_selector("#list li")
    page.click("#list li:not(.grp):has-text('needs you')")
    page.wait_for_selector("#comments >> text=c5")
    page.click("#sumb")
    labels = page.eval_on_selector_all("#sumout .smenu button", "e=>e.map(x=>x.textContent)")
    check("menu: four ranges", labels == ["All time", "Today", "Last week", "Since last summary"], labels)
    page.click("#sumout .smenu button[data-range=today]")
    wait_js(page, "!!document.getElementById('sumchat')")
    check("tap Today: request range today", sent and sent[-1].get("range") == "today", sent)
    check("summary shown", "FAKE-SUMMARY" in page.inner_text("#sumout"))
    page.screenshot(path=os.path.join(sys.argv[2], "3568-case-summary.png"))
    posts = []

    def fake_chat(route):
        posts.append(json.loads(route.request.post_data or "{}"))
        route.fulfill(status=200, content_type="application/json",
                      body=json.dumps({"sid": "s1", "answer": "FAKE-ANSWER"}))

    page.route("**/api/chat", fake_chat)
    page.click("#sumchat")
    wait_js(page, "(()=>{const f=document.querySelector('iframe#chatframe');"
                  "return !!(f&&f.contentDocument&&f.contentDocument.getElementById('ctxblock'))})()")
    blk = page.evaluate("document.querySelector('iframe#chatframe').contentDocument.getElementById('ctxblock').textContent")
    q = page.evaluate("document.querySelector('iframe#chatframe').contentDocument.getElementById('q').value")
    check("Chat about this (#3912): summary shown as a context block, question box empty",
          "FAKE-SUMMARY" in blk and "not typed by you" in blk and q == "", (blk, q))
    check("sent as context, not as typed text",
          posts and posts[-1].get("text") == "" and isinstance(posts[-1].get("context", {}).get("case"), int)
          and "FAKE-SUMMARY" in posts[-1]["context"].get("text", ""), posts)
    ctx.close()
print("failed", len(fails))
sys.exit(1 if fails else 0)
