#!/usr/bin/env bash
# Tests #3396: a long docs page is judged on a 20 KB window at the
# heading of the URL #anchor; no anchor -> the first 20 KB.
# Usage: bash tests/test_check_claims_url_window.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
out=$(python3 -I - "$ROOT/tools/check-claims" <<'PY'
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("cc", sys.argv[1])
mod = u.module_from_spec(u.spec_from_loader("cc", l)); l.exec_module(mod)
fact = "The deep-fact widget limit is 77 units."
pad = "filler line of text for the page\n"
head = "# Intro\nThe head-fact gadget limit is 5 units.\n" + pad * 1250
deep = "## Deep Section\n" + fact + "\n" + pad * 600
page = (head + deep).encode()
assert len(page) > 60000 and page.index(fact.encode()) > 40000
mod.fetch_url = lambda url: page
def has(url, text):
    return text in mod.load_evidence(url)
r = {
 "anchor reaches deep fact": has("https://docs.example.com/p#deep-section", fact),
 "no anchor: head fact kept": has("https://docs.example.com/p", "head-fact"),
 "no anchor: deep fact not read": not has("https://docs.example.com/p", fact),
 "unknown anchor: head window": has("https://docs.example.com/p#nope", "head-fact"),
 "window within 21 KB": len(mod.load_evidence("https://docs.example.com/p#deep-section")) <= 21000,
}
mod.fetch_url = lambda url: b'<p>x</p>' + b"z" * 50000 + b'<h2 id="deep">Deep</h2>' + fact.encode() + b"z" * 30000
r["html id anchor"] = has("https://docs.example.com/p#deep", fact)
for k, v in r.items():
    print(("PASS  " if v else "FAIL  ") + k)
PY
)
echo "$out"
echo "$out" | grep -q '^FAIL' && exit 1
[ "$(echo "$out" | grep -c '^PASS')" = 6 ] || exit 1
