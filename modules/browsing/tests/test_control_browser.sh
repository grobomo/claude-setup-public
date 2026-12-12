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
                 kind="text"):
        s.u, s.kind, s.calls = url, kind, []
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
              approved="#187/c1")
check("approved checkout opens", rc == 0 and
      p.u.endswith("/checkout"))
check("approval logged",
      entries()[-1]["approved"] == "#187/c1")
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
sys.exit(1 if fails else 0)
PY
