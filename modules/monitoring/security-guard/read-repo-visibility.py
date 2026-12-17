#!/usr/bin/env python3
"""Print the GitHub visibility of every repo in the inventory (#258 1b).

  read-repo-visibility.py INVENTORY.md

Reads the table rows of wiki/inventory/projects.md, takes each
https://github.com/OWNER/NAME link (OWNER may be the placeholder USER,
so the owner is the logged-in gh account), and prints one line per repo:
"NAME listed=VISIBILITY actual=VISIBILITY". The security guard hashes
these lines, so a private repo made public is drift. Any failed gh call
makes the exit code 1 (the guard then reports "unreadable": fail closed).
Uses "gh" from PATH (tests put a fake one first).
"""
import re, subprocess, sys

ROW = re.compile(r"^\|\s*([^|]+?)\s*\|[^|]*https://github\.com/[^/\s|]+/([A-Za-z0-9._-]+)[^|]*\|\s*([a-z]+)\s*\|")


def gh(*args):
    r = subprocess.run(("gh",) + args, capture_output=True, text=True, timeout=30)
    if r.returncode:
        raise RuntimeError("gh %s: rc %d" % (args[0], r.returncode))
    return r.stdout.strip()


def main(argv):
    if len(argv) != 1:
        print(__doc__, file=sys.stderr)
        return 2
    repos = []
    with open(argv[0]) as f:
        for line in f:
            m = ROW.match(line)
            if m:
                repos.append((m.group(2), m.group(3)))
    if not repos:
        print("no repos found in " + argv[0], file=sys.stderr)
        return 1
    owner = gh("api", "user", "--jq", ".login")
    rc = 0
    for name, listed in sorted(set(repos)):
        try:
            vis = gh("repo", "view", "%s/%s" % (owner, name), "--json", "visibility", "--jq", ".visibility").lower()
        except Exception as x:  # one bad repo must not hide the others
            vis, rc = "error(%s)" % type(x).__name__, 1
        print("%s listed=%s actual=%s" % (name, listed, vis))
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
