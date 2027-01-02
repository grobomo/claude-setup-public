#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4539: clean() cuts a long message at a line/sentence/word end and marks it.
cd "$(dirname "$0")/.." || exit 1
python3 -I - <<'PY'
import importlib.machinery, importlib.util, sys
ld = importlib.machinery.SourceFileLoader("rctw", "tools/route-cards-to-workers")
spec = importlib.util.spec_from_loader("rctw", ld)
m = importlib.util.module_from_spec(spec); ld.exec_module(m)
bad = 0
def chk(name, ok):
    global bad
    print(("ok   " if ok else "FAIL ") + name)
    bad += not ok
MAX = m.PR_NOTE_MAX
words = ["alpha", "bravo", "charlie", "delta", "supercalifragilistic"]
long = " ".join(words[i % 5] for i in range(400))[:2000]
out = m.clean(long, MAX)
chk("2000 chars cut to at most PR_NOTE_MAX", len(out) <= MAX and len(long) >= 2000)
chk("ends in the marker", out.endswith("full text in the run log]") and "[cut: " in out)
body = out.rsplit("\n[cut:", 1)[0]
chk("no cut word", body.split()[-1] in words and long.startswith(body))
n = int(out.rsplit("[cut: ", 1)[1].split()[0])
chk("marker count is the text left out", n == len(long) - len(body))
lines = "\n".join("line %d of the report" % i for i in range(300))
o2 = m.clean(lines, MAX)
last = o2.rsplit("\n[cut:", 1)[0].split("\n")[-1]
chk("cut at a line end", last.startswith("line ") and last.endswith("report"))
chk("short message unchanged", m.clean("short note") == "short note")
chk("exactly at the limit unchanged", m.clean("x" * 500) == "x" * 500)
o3 = m.clean("word " * 100, 160)
chk("small limit: whole words, no marker", len(o3) <= 160 and o3.endswith("word") and "[cut" not in o3)
chk("one long word still capped", len(m.clean("x" * 3000, MAX)) <= MAX)
sys.exit(1 if bad else 0)
PY
