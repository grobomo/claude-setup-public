#!/bin/bash
# Test pain chain segment rotation (#3200): hash continuity across the
# boundary, refusal to overwrite an existing segment. Throwaway dir only.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
python3 -I - "$PWD/modules/pain/scorer" "$T" <<'PY'
import os, stat, sys
sys.path.insert(0, sys.argv[1])
import pain_chain as pc
d = sys.argv[2]
fail = 0
def check(name, cond):
    global fail
    print(("ok: " if cond else "FAIL: ") + name)
    fail |= not cond
LIM = 3
UMASK = os.umask(0); os.umask(UMASK)
for i in range(1, 8):
    pc.append_segment(d, {"seq": i}, limit=LIM)
check("7 lines, limit 3 -> 3 segments", pc.segments(d) == [1, 2, 3])
check("segment files hold 3,3,1 lines", [len(pc._lines(os.path.join(d, pc.seg_name(n)))) for n in (1, 2, 3)] == [3, 3, 1])
last1 = pc._lines(os.path.join(d, "chain-0001.log"))[-1]
first2 = pc._lines(os.path.join(d, "chain-0002.log"))[0]
import json
j = json.loads(first2)
check("first prev of segment 2 = hash of last line of segment 1", j["prev"] == pc._hash(last1))
check("first line records sealed file and count", j["data"]["sealed"] == "chain-0001.log" and j["data"]["sealed_lines"] == 3 and j["data"]["segment"] == 2 and j["data"]["seq"] == 4)
check("verify_dir ok across boundaries", pc.verify_dir(d) == (True, None))
check("mode 0640 on new segment", stat.S_IMODE(os.stat(os.path.join(d, "chain-0002.log")).st_mode) == 0o640 & ~UMASK)
try:
    pc.start_segment(d, 2, pc.GENESIS, {"x": 1})
    check("second rotation onto existing file refuses", False)
except FileExistsError:
    check("second rotation onto existing file refuses", True)
check("refused attempt left segment 2 unchanged", pc._lines(os.path.join(d, "chain-0002.log"))[0] == first2)
# edit a sealed file: the next segment's first prev no longer matches
p1 = os.path.join(d, "chain-0001.log")
txt = open(p1).read().replace('"seq":3', '"seq":9')
open(p1, "w").write(txt)
check("edit in sealed segment 1 detected", pc.verify_dir(d) == (False, (2, 1)))
sys.exit(fail)
PY
