#!/usr/bin/env python3
"""split_followups (#4630, part of #1728): a merged worker PR's split
list gets an owner. route-start asks a worker that cannot fit a card in
one PR to say how to split the rest; before this nothing read it
(RCA wiki/rca/0155-split-list-has-no-owner.md).

lines(body): the numbered lines ("1. TEXT" or "1) TEXT") under the first
heading that starts with "Split" (2+ hashes), e.g. "## Split" or
"## Split (follow-up cards)". No such heading -> [].

file(pr, card, body, ...): sends each line once to tools/delegate as
"TEXT (part of #CARD, split from PR URL)". State STATE_DIR/
split-followups.json = {PR: [line numbers filed]}; a line already in it
is skipped, so a second sweep files nothing. A failed delegate call is
not recorded: the next sweep tries that line again. Returns the number
of lines filed now.

CLI (for a by-hand run and the test): split_followups.py PR CARD
reads the PR body with gh (env GH, REPO) and files it.
Env: STATE_DIR, SPLIT_DELEGATE (default tools/delegate).
"""
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
HEAD = re.compile(r"\s{0,3}(#{2,6})\s+split\b", re.I)
ANY_HEAD = re.compile(r"\s{0,3}(#{1,6})\s")
ITEM = re.compile(r"\s{0,3}[0-9]+[.)]\s+(.*\S)")
# delegate refuses fix/bug text without an RCA line (#4005).
RCA_NOTE = "RCA: none because it is a split follow-up of a merged PR"


def lines(body):
    out, level = [], None
    for line in (body or "").splitlines():
        h = ANY_HEAD.match(line)
        if level is None:
            m = HEAD.match(line)
            if m:
                level = len(m.group(1))
            continue
        if h and len(h.group(1)) <= level:
            break
        m = ITEM.match(line)
        if m:
            out.append(m.group(1))
    return out


def state_path(state_dir):
    return os.path.join(state_dir, "split-followups.json")


def load(state_dir):
    try:
        with open(state_path(state_dir), encoding="utf-8") as f:
            v = json.load(f)
        return v if isinstance(v, dict) else {}
    except (OSError, ValueError):
        return {}


def save(state_dir, st):
    path = state_path(state_dir)
    os.makedirs(state_dir, mode=0o700, exist_ok=True)
    with open(path + ".tmp", "w", encoding="utf-8") as f:
        json.dump(st, f)
    os.replace(path + ".tmp", path)


def run(cmd):
    p = subprocess.run(cmd, capture_output=True, text=True)
    return p.returncode


def file(pr, card, body, repo, state_dir, delegate=None, call=run,
         log=print):
    items = lines(body)
    if not items:
        return 0
    delegate = delegate or os.path.join(HERE, "delegate")
    st = load(state_dir)
    done = set(st.get(str(pr), []))
    url = f"https://github.com/{repo}/pull/{pr}"
    filed = 0
    for i, text in enumerate(items, 1):
        if i in done:
            continue
        msg = f"{text} (part of #{card}, split from PR {url}) {RCA_NOTE}"
        if call([delegate, msg, "--draft"]):  # #4759: not a full spec
            log(f"PR {pr}: split line {i} not filed (delegate failed)")
            continue
        done.add(i)
        filed += 1
        st[str(pr)] = sorted(done)
        save(state_dir, st)
    log(f"PR {pr}: {filed} split line(s) filed, {len(items)} in list")
    return filed


def main(argv):
    if len(argv) != 2 or not all(a.isdigit() for a in argv):
        print("usage: split_followups.py PR CARD", file=sys.stderr)
        return 2
    pr, card = argv
    gh, repo = os.environ.get("GH", "gh"), os.environ.get("REPO", "")
    p = subprocess.run([gh, "pr", "view", pr, "-R", repo, "--json", "body"],
                       capture_output=True, text=True)
    try:
        body = json.loads(p.stdout).get("body") if p.returncode == 0 else None
    except (ValueError, AttributeError):
        body = None
    if body is None:
        print(f"PR {pr}: cannot read body", file=sys.stderr)
        return 1
    sd = os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")
    file(pr, card, body, repo, sd,
         delegate=os.environ.get("SPLIT_DELEGATE"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
