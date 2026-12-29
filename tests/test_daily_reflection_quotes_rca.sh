#!/bin/bash
# #4101, RCA 0051: a daily reflection that quotes a wiki RCA line
# lists that wiki/PATH.md:LINE as its own Evidence entry, and the
# claim gate passes it (a fake check-claims hook stands in for the
# model: it refuses unless the cite is an entry).
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/root/wiki/rca" "$T/day" "$T/state"
printf '# x\n\nNo alarm on reply time.\n' \
  > "$T/root/wiki/rca/0001-x.md"
echo "facts" > "$T/day/facts.md"
cat > "$T/hook" <<'H'
#!/bin/bash
sed -n '/^Evidence:/,$p' "$1" | grep -q 'wiki/rca/0001-x.md:3' \
  || { echo "evidence says no: quote"; exit 1; }
H
chmod +x "$T/hook"
export STATE_DIR="$T/state" CLAIM_GATE_GIT_DIR="$T/root"
export CLAIM_GATE_HOOK="$T/hook"
python3 -I - "$R" "$T/day" <<'P'
import importlib.util, sys
r, d = sys.argv[1], sys.argv[2]
sys.path.insert(0, r + "/tools")
import claim_gate
sp = importlib.util.spec_from_file_location(
    "pdr", r + "/modules/claude/daily-reflection/"
    "post-daily-reflection.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
fails = 0
def ok(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond
c = ("# Daily reflection\n\nIt was slow because the RCA found 'No alarm on reply"
     " time.' (wiki/rca/0001-x.md:3, wiki/rca/0001-x.md:99).\n")
full = c + m.evidence_part(m.keep_facts(d, "2026-12-29", c))
ok("cite is an Evidence entry",
   "2. wiki/rca/0001-x.md:3\n" in full)
ok("line past the end is not listed", ":99\n" not in full)
p = claim_gate.check(full, "daily-reflection")
ok("claim gate passes: %r" % p, p == [])
sys.exit(1 if fails else 0)
P
