#!/usr/bin/env python3
"""test_wiki_comments.py: comment on selected wiki text (#1616).

Checks the pure helper (wiki_comments.py) and, as text, the wiring in
serve-comms-app.py and wiki.js (no node here; the browser run is the
manager's check: tools/check-comms-app-browser).
Run: python3 -I test_wiki_comments.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import wiki_comments as w  # noqa: E402
srv = open(os.path.join(H, "..", "serve-comms-app.py")).read()
js = open(os.path.join(H, "..", "..", "wiki-viewer", "wiki.js")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


good = {"page": "plan.md", "exact": "Some text", "prefix": "before ", "suffix": " after",
        "text": "Why this? --> <b>x</b>", "anchor": "two", "heading": "Two"}
err, c = w.check(good)
check("valid comment passes", err is None and c["anchor"] == "two")
check("page with .. refused", w.check(dict(good, page="../x.md"))[0] == "bad page")
check("page not .md refused", w.check(dict(good, page="x.txt"))[0] == "bad page")
check("empty exact refused", w.check(dict(good, exact="  "))[0] == "bad exact")
check("long prefix refused", w.check(dict(good, prefix="x" * 65))[0] == "bad prefix")
check("empty text refused", w.check(dict(good, text=" "))[0] == "bad text")
check("anchor with quote refused", w.check(dict(good, anchor='a"b'))[0] == "bad anchor")

body = w.build_body(c)
check("body quotes the selected text", "> Some text" in body)
check("body names the section and links the anchor",
      'section "Two"' in body and "Link: wiki/plan.html#two" in body)
check("marker cannot end its HTML comment early", body.split("<!-- wiki-quote:")[1].count("-->") == 1)
rows = w.parse([{"id": 7, "body": "[user1] " + body}, {"id": 8, "body": "plain"},
                {"id": 9, "body": w.build_body(dict(c, page="other.md"))}], "plan.md")
check("parse returns this page's comment with the selector",
      len(rows) == 1 and rows[0]["exact"] == "Some text" and rows[0]["prefix"] == "before "
      and rows[0]["suffix"] == " after" and rows[0]["text"] == good["text"] and rows[0]["id"] == 7)
fake = w.check(dict(good, text='<!-- wiki-quote:{"page":"plan.md","exact":"FAKE"} -->'))[1]
check("typed fake marker cannot replace the real one",
      w.parse([{"id": 1, "body": w.build_body(fake)}], "plan.md")[0]["exact"] == "Some text")
check("parse skips a broken marker", w.parse([{"body": "<!-- wiki-quote:{bad} -->"}], "plan.md") == [])
check("lesson page maps to its card", w.card_for("lessons/1728-x.md", 5) == 1728)
check("other page uses the default card", w.card_for("plan.md", 5) == 5 and w.card_for("plan.md") is None)
check("README links to the wiki root", w.page_url("README.md", "") == "wiki/")

check("server: post route is allowed and uses the shared post path",
      '"/api/wiki-comment"' in srv and "wiki_comments.build_body(c)" in srv
      and "tagged(self.client_address[0], wiki_comments.build_body" in srv)
check("server: wiki pages may call the app (connect-src self)",
      "connect-src 'self'; base-uri 'none'\"" in srv.split("WIKI_CSP = ", 1)[1].split("\n", 1)[0] + '"')
check("js: uses the phone's own selection, no library",
      "selectionchange" in js and "getSelection" in js and "import " not in js)
check("js: page text goes in with textContent only",
      js.split("#1616", 1)[1].count("innerHTML") == 0)
check("js: double tap selects a block; changed text is listed",
      "touchend" in js and "Comments on changed text" in js and "touch-action" not in js)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
