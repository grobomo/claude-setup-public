#!/usr/bin/env python3
"""delegate_steps (#4774, dl-62421267, part of #1728): step coverage of
a delegate. A delegate TEXT with "Plan:" and numbered steps "1. ... 2. ..."
gives steps 1..N. A card that covers it carries a checklist, one line
per step:
  Step N: this card (PR #123)     or  (test: tests/x.sh)
  Step N: card #456
  Step N: skip: REASON
delegate_steps.py --checklist TEXTFILE   print the empty checklist
delegate_steps.py --check TEXTFILE BODYFILE   exit 1, naming each
  step with no mark or a "this card" mark with no evidence.
delegate_steps.py --backfill STATE_DIR BODYCMD   list every gap of every
  delegate; BODYCMD KEY prints the card body (exit 1 when gaps).
"this card" evidence = "PR #N" or "test: PATH" (PATH must exist).
"""
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..")


def steps(text):
    """Numbered steps after 'Plan:' as [(n, text)], counting 1,2,3..."""
    i = text.find("Plan:")
    if i < 0:
        return []
    rest = text[i + 5:]
    out, want, pos = [], 1, None
    for m in re.finditer(r"(?:^|\s)(\d+)\.\s", rest):
        if int(m.group(1)) != want:
            continue
        if pos is not None:
            out.append((want - 1, rest[pos:m.start()].strip()))
        pos, want = m.end(), want + 1
    if pos is not None:
        out.append((want - 1, rest[pos:].strip()))
    return out


def problems(text, body):
    """One message per step lacking a valid mark."""
    marks = {}
    for m in re.finditer(r"(?mi)^\W*Step (\d+):\s*(.*)$", body):
        marks[int(m.group(1))] = m.group(2).strip()
    bad = []
    for n, s in steps(text):
        mk = marks.get(n)
        if not mk:
            bad.append("step %d has no mark (this card / card #N / skip: REASON): %s"
                       % (n, s[:60]))
        elif re.match(r"this card\b", mk, re.I):
            t = re.search(r"test: *(\S+?)[).,]*(\s|$)", mk)
            ok = re.search(r"\bPR #\d+", mk) or (
                t and os.path.exists(os.path.join(ROOT, t.group(1))))
            if not ok:
                bad.append("step %d says this card but has no evidence"
                           " (PR #N or test: PATH)" % n)
        elif re.match(r"card #\d+", mk, re.I):
            pass
        elif re.match(r"skip:\s*\S", mk, re.I):
            pass
        else:
            bad.append("step %d mark not understood: %s" % (n, mk[:40]))
    return bad


def backfill(state, body_cmd):
    """Keys of delegates (newest text per key) with steps not all marked
    in the body that BODY_CMD KEY prints. One line per gap."""
    import json
    import subprocess
    texts = {}
    with open(os.path.join(state, "delegate.jsonl"), encoding="utf-8") as f:
        for line in f:
            try:
                r = json.loads(line)
            except ValueError:
                continue
            if r.get("text"):
                texts[r["key"]] = r["text"]
    gaps = []
    for k, t in sorted(texts.items()):
        if not steps(t):
            continue
        r = subprocess.run([body_cmd, k], capture_output=True, text=True)
        for b in problems(t, r.stdout):
            gaps.append("%s: %s" % (k, b))
    return gaps


def main(argv):
    if len(argv) == 3 and argv[0] == "--backfill":
        gaps = backfill(argv[1], argv[2])
        print("\n".join(gaps))
        return 1 if gaps else 0
    if len(argv) == 2 and argv[0] == "--checklist":
        for n, s in steps(open(argv[1], encoding="utf-8").read()):
            print("Step %d: ?   (%s)" % (n, s[:50]))
        return 0
    if len(argv) == 3 and argv[0] == "--check":
        bad = problems(open(argv[1], encoding="utf-8").read(),
                       open(argv[2], encoding="utf-8").read())
        for b in bad:
            print("delegate_steps: " + b, file=sys.stderr)
        return 1 if bad else 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
