#!/usr/bin/env python3
"""#2153: every poster listed `via-secretary` in tests/claim-gate-posters.txt
must say with a voice the claim gate exempts (last word router|service, #1607),
or carry the note word `gated-voice-ok` (checked: its text never looks like
a result claim) or `gated-voice-todo` (known gap, own card). Lesson 2010: a retry loop on text the gate
refuses never succeeds. Static check of each `--as X` argument; X is a
literal or a NAME assigned a literal in the same file.
MUTATE_DIR: dir to read (default: the repo)."""
import os, re, sys
D = os.environ.get("MUTATE_DIR") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
LIST = os.path.join(D, "tests", "claim-gate-posters.txt")
VOICE = re.compile(r"\bL[1-4] [a-z][a-z0-9-]*")
EXEMPT = ("router", "service")
bad = []
for line in open(LIST):
    f, _, rest = line.rstrip("\n").partition("|")
    kind, _, note = rest.partition("|")
    if kind != "via-secretary" or ("gated-voice-ok" in note or "gated-voice-todo" in note) or f.startswith("#"):
        continue
    src = open(os.path.join(D, f)).read()
    voices = []
    for m in re.finditer(r"""--as["',\s]+(?:(["'])(.*?)\1|([A-Za-z_]\w*))""", src):
        if m.group(2) is not None:
            voices.append(m.group(2))
        else:
            for a in re.finditer(r"^\s*%s\s*=\s*(.*)$" % re.escape(m.group(3)), src, re.M):
                voices += VOICE.findall(a.group(1))
    gated = [v for v in voices if VOICE.search(v) and v.split()[-1].rstrip("]") not in EXEMPT]
    if gated:
        bad.append("%s: say --as %s is not an exempt voice" % (f, sorted(set(gated))))
for b in bad:
    print("FAIL", b)
if not bad:
    print("ok: via-secretary posters use exempt voices")
sys.exit(1 if bad else 0)
