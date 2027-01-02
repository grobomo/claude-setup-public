#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4962: "(part of #N;" and "(part of #N," count as part-of; a
# missing p0-of label is healed once.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
out=$(python3 -I - "$R/tools" "$T" <<'PY'
import sys, os, importlib.machinery
tools, T = sys.argv[1], sys.argv[2]
sys.path.insert(0, tools)
import part_of, worker_card, filer_route_label as f
for t, want in (("a (part of #7)", [7]), ("dl-x: (part of #7; text)", [7]),
                ("x (part of #7, more)", [7]), ("x (part of #70 more)", []),
                ("x (part of #7)(part of #8;", [7, 8]), ("none", [])):
    print("parser", t, part_of.parents(t) == want)
    print("worker_card", t, [int(x) for x in worker_card.PART_OF.findall(t)] == want)
os.environ["STATE_DIR"] = T
open(T + "/P0", "w").write('{"card": 9}')
print("filer", f.route_label("dl-x: (part of #9; text)") == "p0-of-9")
print("filer-comma", f.route_label("(part of #9, text)") == "p0-of-9")
b = importlib.machinery.SourceFileLoader("board", tools + "/board").load_module()
c = lambda n, t, l: {"content": {"number": n}, "title": t, "labels": l, "state": "OPEN", "status": "Queued"}
every = [c(9, "P0", ["p0-of-9"]), c(10, "A (part of #9; x)", []), c(11, "B (part of #9, x)", []),
         c(12, "C (part of #9)", ["p0-of-9"])]
calls = []
d = T + "/done"
got = b.p0_label_heal(every, "O/R", lambda n, l: calls.append((n, l)), d)
print("heal", got == [10, 11] and calls == [(10, "p0-of-9"), (11, "p0-of-9")])
print("dedupe-log", open(d).read().split() == ["10:p0-of-9", "11:p0-of-9"])
PY
)
echo "$out" | grep -v "^heal\|^filer\|^parser\|^worker\|^dedupe" 
echo "$out" | grep -q "False" && no "a check printed False" || ok "all checks True"
echo "$out" | grep -q "^heal True" && ok "heal adds both labels" || no "heal"
[ "$fail" = 0 ]
