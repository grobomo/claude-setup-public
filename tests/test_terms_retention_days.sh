#!/usr/bin/env bash
# #4646: the days the terms page promises under "What we keep" equal
# retention_days of every consent profile. Profiles must agree and
# each has the key; each line naming retention_days gives that number.
# PROFILES and TERMS override the inputs (mutations).
# Usage: bash tests/test_terms_retention_days.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PROFILES=${PROFILES:-$D/wiki/legal/consent-profiles}
TERMS=${TERMS:-$D/wiki/legal/terms-and-risks.md}
out=$(python3 -I - "$PROFILES" "$TERMS" <<'PY'
import glob, json, re, sys
prof, terms = sys.argv[1:3]
errs, vals = [], {}
files = sorted(glob.glob(prof + "/*.json"))
if not files:
    errs.append("no profiles in " + prof)
for f in files:
    try:
        v = json.load(open(f)).get("retention_days")
    except Exception as e:
        errs.append("%s: unreadable (%s)" % (f, e)); continue
    if not isinstance(v, int) or isinstance(v, bool):
        errs.append("%s: retention_days missing or not a number" % f)
    else:
        vals[f] = v
if len(set(vals.values())) > 1:
    errs.append("profiles differ: %s" % vals)
text = open(terms).read()
m = re.search(r"^## What we keep\n(.*?)(?=^## |\Z)", text, re.S | re.M)
if not m:
    errs.append("terms page has no 'What we keep' part")
else:
    lines = [l for l in m.group(1).splitlines() if "retention_days" in l]
    if not lines:
        errs.append("no line names retention_days")
    for l in lines:
        n = re.findall(r"\((\d+) days", l)
        if len(n) != 1:
            errs.append("line has no single '(N days' number: " + l[:60])
        elif vals and {int(n[0])} != set(vals.values()):
            errs.append("terms say %s days, profiles say %s" % (n[0], sorted(set(vals.values()))))
print("\n".join(errs) if errs else "TIED")
PY
)
if [ "$out" = TIED ]; then echo "PASS terms retention days equal the profiles"; exit 0; fi
echo "FAIL: $out"; exit 1
