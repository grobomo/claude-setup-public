"""Retire a held-out scenario whose text leaked into PR text (#3199, plan H3).
usage: python3 -I heldout_leak.py STORE PR_JSON
PR_JSON = gh pr list --json number,title,body,comments,reviews.
A scenario in STORE/active leaked when its token (canary_scan, #3179) or any
RUN-char run of its `input` text is in the PR text. It moves to
STORE/retired and never comes back. Prints only counts, never a token,
a name or text."""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import canary_scan  # noqa: E402

RUN = 40
MIN_DISTINCT = 8  # a run of spaces or dashes is not a fixture


def strings(x):
    if isinstance(x, str):
        yield x
    elif isinstance(x, dict):
        for v in x.values():
            yield from strings(v)
    elif isinstance(x, list):
        for v in x:
            yield from strings(v)


def runs(texts):
    out = set()
    for t in texts:
        for i in range(len(t) - RUN + 1):
            g = t[i:i + RUN]
            if len(set(g)) >= MIN_DISTINCT:
                out.add(g)
    return out


def pr_text(prs):
    out = []
    for p in prs:
        if not isinstance(p, dict):
            continue
        for k in ("title", "body"):
            if isinstance(p.get(k), str):
                out.append(p[k])
        for k in ("comments", "reviews"):
            for c in p.get(k) or []:
                if isinstance(c, dict) and isinstance(c.get("body"), str):
                    out.append(c["body"])
    return out


def text_leaks(grams, haystacks):
    """True when a gram of the scenario input is in any haystack text."""
    for t in haystacks:
        for i in range(len(t) - RUN + 1):
            if t[i:i + RUN] in grams:
                return True
    return False


def leaked(scn, prs, hay):
    tok = scn.get("token")
    if isinstance(tok, str) and len(tok) >= canary_scan.MIN_LEN \
            and canary_scan.scan(prs, tok):
        return True
    return text_leaks(runs(strings(scn.get("input"))), hay)


def run(store, prs):
    act = os.path.join(store, "active")
    ret = os.path.join(store, "retired")
    os.makedirs(ret, mode=0o700, exist_ok=True)
    hay = pr_text(prs)
    kept = moved = 0
    for name in sorted(os.listdir(act)):
        p = os.path.join(act, name)
        try:
            with open(p, encoding="utf-8") as f:
                scn = json.load(f)
        except (OSError, ValueError):
            continue
        if isinstance(scn, dict) and leaked(scn, prs, hay):
            os.rename(p, os.path.join(ret, name))
            moved += 1
        else:
            kept += 1
    return kept, moved


def main(argv):
    if len(argv) != 3 or not os.path.isdir(os.path.join(argv[1], "active")):
        print("usage: heldout_leak.py STORE PR_JSON", file=sys.stderr)
        return 2
    try:
        with open(argv[2], encoding="utf-8") as f:
            prs = json.load(f)
        if not isinstance(prs, list):
            raise ValueError
        kept, moved = run(argv[1], prs)
    except (OSError, ValueError) as e:
        print("heldout_leak: %s" % type(e).__name__, file=sys.stderr)
        return 2
    print("kept %d retired %d" % (kept, moved))
    return 1 if moved else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
