#!/bin/sh
# Tests for control-browser.py (#187):
# fake page, no browser.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
exec python3 -I - "$D" "$T" <<'PY'
import importlib.util, json, os, sys
d, t = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location(
    "c", os.path.join(d, "control-browser.py"))
c = importlib.util.module_from_spec(spec)
spec.loader.exec_module(c)
c.LOG = os.path.join(t, "a.log")
fails = 0

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

class Fake:
    def __init__(s, url="https://shop.example/item",
                 kind="text", label="Next"):
        s.u, s.kind, s.calls = url, kind, []
        s.label = label
    def call(s, m, **p):
        s.calls.append((m, p))
        if m == "Page.navigate":
            s.u = p["url"]
        return {}
    def js(s, e):
        s.calls.append(("js", e))
        if e == "location.href":
            return s.u
        if "e.type" in e:
            return s.kind
        if "aria-label" in e:
            return s.label
        return "TEXT"
    def url(s):
        return s.u

def entries():
    return [json.loads(l) for l in open(c.LOG)]

for u in ["https://a.example/checkout",
          "https://a.example/gp/buy/x",
          "https://a.example/account/settings",
          "https://a.example/billing"]:
    check("deny: " + u, c.denied(u))
check("allow: plain page",
      not c.denied("https://a.example/item/42"))

p = Fake()
rc, _ = c.act(p, "open", ["https://a.example/checkout"])
check("open checkout refused (3)", rc == 3)
check("refused: no navigate", not any(
    m == "Page.navigate" for m, _ in p.calls))
check("refused: logged", entries()[-1]["result"]
      == "refused")
rc, _ = c.act(p, "open", ["https://a.example/checkout"],
              approved="#187/c1", verify=lambda r, u: "")
check("approved checkout opens", rc == 0 and
      p.u.endswith("/checkout"))
check("approval logged",
      entries()[-1]["approved"] == "#187/c1")
rc, _ = c.act(p, "open", ["https://a.example/checkout"],
              approved="x", verify=lambda r, u: "no")
check("failed approval refused", rc == 3
      and entries()[-1]["why"] == "no")
rc, _ = c.act(Fake("https://a.example/payment"),
              "click", ["#pay"])
check("click on deny page refused", rc == 3)

p = Fake(kind="password")
c.act(p, "type", ["#pw", "hunter2"])
raw = open(c.LOG).read()
check("password masked", "hunter2" not in raw
      and entries()[-1]["text"] == "***")
p = Fake(kind="text")
c.act(p, "type", ["#q", "socks"])
check("normal text logged",
      entries()[-1]["text"] == "socks")
p = Fake(kind=None)
rc, _ = c.act(p, "click", ["#nope"])
check("missing element -> 2", rc == 2)
check("bad args -> 2", c.main([], lambda: Fake()) == 2
      and c.main(["type", "#a"], lambda: Fake()) == 2
      and c.main(["open"], lambda: Fake()) == 2)
for lab in ["Buy now", "Place your order", "Pay $20",
            "Confirm purchase", "Delete account"]:
    rc, _ = c.act(Fake(label=lab), "click", ["#b"])
    check("button refused: " + lab, rc == 3)
p = Fake(label="Add to list")
rc, _ = c.act(p, "click", ["#b"])
check("plain button clicks", rc == 0 and any(
    ".click()" in str(x) for x in p.calls))
check("label logged", entries()[-1]["label"] == "Add to list")
p = Fake(label="Buy now")
rc, _ = c.act(p, "click", ["#b"], approved="r",
              verify=lambda r, u: "")
check("approved buy button clicks", rc == 0)
rc, out = c.act(Fake(label="Buy now"), "click", ["#b"],
                approved="r")
check("interim: yes not trusted (#187)",
      rc == 3 and "#187" in out)
rc, _ = c.act(Fake(), "open", ["https://a.example/checkout"],
              approved="r")
check("interim: deny URL stays refused", rc == 3)
check("words inside words ok", not c.DENY_TEXT.search(
    "Payload repayment Ordered list"))

# check_approval with a fake GitHub API
U = "https://a.example/checkout?item=7"
G = "https://github.com/me/r/issues/5#issuecomment-"
def api(ask_body=U, yes_by="me", yes_body="Yes buy it",
        issue=5):
    def f(path, paginate=False):
        if paginate:
            return [{"id": 10, "user": {"login": "bot"},
                     "body": "old ask https://x/checkout"},
                    {"id": 20, "user": {"login": "bot"},
                     "body": "Buy? " + ask_body},
                    {"id": 30, "user": {"login": yes_by},
                     "body": yes_body},
                    {"id": 40, "user": {"login": "bot"},
                     "body": "later " + U}]
        return {"user": {"login": yes_by}, "body": yes_body,
                "issue_url": f"https://api/x/issues/{issue}"}
    return f
used = os.path.join(t, "used")
ca = c.check_approval
check("approval: good yes", ca(G + "30", U, api(), used) == "")
check("approval: one use only",
      "already" in ca(G + "30", U, api(), used))
check("approval: bad ref", "URL" in ca("#5", U, api(), used))
check("approval: not owner",
      "owner" in ca(G + "31", U, api(yes_by="bot"), used))
check("approval: not yes",
      "yes" in ca(G + "32", U, api(yes_body="no"), used))
check("approval: yesterday is not yes", ca(
    G + "33", U, api(yes_body="yesterday"), used) != "")
check("approval: ask names other URL",
      "URL" in ca(G + "34", U, api(ask_body="https://x/y"), used))
check("approval: other issue",
      "issue" in ca(G + "35", U, api(issue=6), used))
sys.exit(1 if fails else 0)
PY
