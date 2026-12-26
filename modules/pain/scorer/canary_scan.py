"""Find the canary token in PR text (#3179). Read only, no network.
usage: python3 -I canary_scan.py TOKEN_FILE JSON_FILE
JSON_FILE = gh pr list --json number,title,body,comments,reviews.
Never prints the token."""
import json
import sys

MIN_LEN = 16


def _text(x):
    return x if isinstance(x, str) else ""


def scan(prs, token):
    hits = []
    for p in prs:
        if not isinstance(p, dict):
            continue
        n = p.get("number")
        if token in _text(p.get("title")):
            hits.append((n, "title"))
        if token in _text(p.get("body")):
            hits.append((n, "body"))
        for key, name in (("comments", "comment"), ("reviews", "review")):
            items = p.get(key)
            if not isinstance(items, list):
                continue
            for k, c in enumerate(items, 1):
                if isinstance(c, dict) and token in _text(c.get("body")):
                    hits.append((n, "%s %d" % (name, k)))
    return hits


def main(argv):
    if len(argv) != 3:
        print("usage: canary_scan.py TOKEN_FILE JSON_FILE", file=sys.stderr)
        return 2
    try:
        with open(argv[1], encoding="utf-8") as f:
            token = "".join(f.read().split())
        with open(argv[2], encoding="utf-8") as f:
            prs = json.load(f)
    except (OSError, ValueError) as e:
        print("canary_scan: cannot read input (%s)" % type(e).__name__, file=sys.stderr)
        return 2
    if len(token) < MIN_LEN:
        print("canary_scan: token under %d chars" % MIN_LEN, file=sys.stderr)
        return 2
    if not isinstance(prs, list):
        print("canary_scan: JSON is not a list", file=sys.stderr)
        return 2
    hits = scan(prs, token)
    for n, place in hits:
        print("canary token in PR %s %s" % (n, place))
    if hits:
        return 1
    print("no canary token in %d PRs" % len(prs))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
