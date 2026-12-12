#!/usr/bin/python3 -I
"""Post one day's reflection to GitHub (#206, plan step 4).

Usage: post-daily-reflection.py DIR OWNER/NAME#N
DIR holds facts.md, patterns.md, proposals.md (from
run-daily-reflection.py). For each "## N. TITLE" section of
proposals.md: one card in "Waiting on user" with a yes|no ask.
Then one comment on the pinned issue OWNER/NAME#N: facts,
patterns, links to the new cards, cost. Writes DIR/posted so a
second run posts nothing. Exit 0 ok (or already posted), 2 error.
Plan: wiki/plans/daily-reflection.md
"""
import os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
BOARD = os.path.join(ROOT, "tools", "board")
SECRETARY = os.path.join(ROOT, "tools", "secretary")
ASK = "<!-- ask: yes|no -->"
MAX_CARDS = 3  # the Opus prompt asks for 1-3


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True,
                          timeout=120, **kw)


def split_proposals(text):
    """[(title, body)] for each '## N. TITLE' section."""
    parts = re.split(r"(?m)^## +\d+\.\s*(.+)$", text)
    out = []
    for i in range(1, len(parts) - 1, 2):
        body = parts[i + 1].strip().rstrip("-").strip()
        out.append((parts[i].strip(), body))
    return out[:MAX_CARDS]


def read(d, name):
    with open(os.path.join(d, name), encoding="utf-8") as f:
        return f.read().strip()


def cost(d):
    """Last costs.log line for this day, or ''."""
    p = os.path.join(os.path.dirname(os.path.abspath(d)), "costs.log")
    day = os.path.basename(os.path.abspath(d))
    try:
        lines = [x for x in open(p) if x.startswith(day)]
    except OSError:
        return ""
    return lines[-1].split(" ", 2)[2].strip() if lines else ""


def main(argv, runner=run):
    if len(argv) != 2 or not re.fullmatch(r"[\w.-]+/[\w.-]+#\d+",
                                          argv[1]):
        print(__doc__.splitlines()[2], file=sys.stderr)
        return 2
    d, target = argv
    mark = os.path.join(d, "posted")
    if os.path.exists(mark):
        print(f"{d}: already posted")
        return 0
    try:
        facts, pat, pro = (read(d, n) for n in
                           ("facts.md", "patterns.md", "proposals.md"))
    except OSError as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    day = os.path.basename(os.path.abspath(d))
    made = os.path.join(d, "cards.txt")  # survives a failed say
    cards = open(made).read().splitlines() \
        if os.path.exists(made) else []
    for title, body in split_proposals(pro):
        if any(x.endswith(" " + title) for x in cards):
            continue
        text = (f"From the daily reflection {day}.\n\n"
                f"{body}\n\nApprove this change?\n\n{ASK}\n")
        r = runner([BOARD, "add", "Waiting on user",
                    f"Reflection: {title}"[:120], text])
        m = re.search(r": #(\d+) ", r.stdout)
        if r.returncode != 0 or not m:
            print(f"error: board add: {r.stderr.strip()[-200:]}",
                  file=sys.stderr)
            return 2
        cards.append(f"- #{m.group(1)} {title}")
        with open(made, "a") as f:
            f.write(cards[-1] + "\n")
    c = cost(d)
    comment = (f"# Daily reflection {day}\n\n{facts}\n\n{pat}\n\n"
               "## Proposals (yes|no on each card)\n\n"
               + ("\n".join(cards) or "None today.")
               + (f"\n\nCost: {c}" if c else "") + "\n")
    path = os.path.join(d, "comment.md")
    with open(path, "w", encoding="utf-8") as f:
        f.write(comment)
    r = runner([SECRETARY, "say", target, "-F", path])
    if r.returncode != 0:
        print(f"error: say: {r.stderr.strip()[-200:]}",
              file=sys.stderr)
        return 2
    with open(mark, "w") as f:
        f.write("\n".join(cards) + "\n")
    print(f"{d}: posted {len(cards)} card(s) + comment on {target}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
