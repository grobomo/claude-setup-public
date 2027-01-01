#!/usr/bin/env python3
"""#4756 (RCA 0174 prevention part 2): every item kind tools/secretary queues
has an owner row in tools/secretary-kind-owners.map, and the owner exists.
ROOT env overrides the tree (mutation runs)."""
import os, re, sys

ROOT = os.environ.get("ROOT") or os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
src = open(os.path.join(ROOT, "tools", "secretary"), encoding="utf-8").read()

kinds = set()
for name in ("LOCAL_KINDS", "HUB_KINDS"):
    m = re.search(r"^%s = \(([^)]*)\)" % name, src, re.M)
    assert m, "%s not found in tools/secretary" % name
    kinds |= set(re.findall(r"[\"']([a-z0-9-]+)[\"']", m.group(1)))
for m in re.finditer(r"kind *(?:=|!=|IN|NOT IN) *\(?((?:'[a-z0-9-]+',? *)+)", src):
    kinds |= set(re.findall(r"'([a-z0-9-]+)'", m.group(1)))
kinds |= set(re.findall(r'ik, kind, body, what = [^\n]*?"([a-z0-9-]+)", "\(', src))
assert len(kinds) >= 10, "kind extraction broke: %s" % sorted(kinds)

owners = {}
for ln in open(os.path.join(ROOT, "tools", "secretary-kind-owners.map"), encoding="ascii"):
    ln = ln.strip()
    if ln and not ln.startswith("#"):
        k, o = ln.split(None, 1)
        owners[k] = o.strip()

bad = []
for k in sorted(kinds):
    o = owners.get(k)
    if not o:
        bad.append("kind %s has no owner row in tools/secretary-kind-owners.map" % k)
        continue
    p = o[len("planned:"):] if o.startswith("planned:") else o
    if o != "manager-by-design" and not os.path.exists(os.path.join(ROOT, p)):
        bad.append("kind %s: owner %s does not exist" % (k, o))
for k in sorted(set(owners) - kinds):
    bad.append("map row %s is not a kind tools/secretary queues" % k)
for b in bad:
    print("FAIL " + b)
print("kinds: " + " ".join(sorted(kinds)))
sys.exit(1 if bad else 0)
