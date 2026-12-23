#!/usr/bin/env python3
"""Shared filter for the comment producers bad-post and duplicate-post
(#2297). Reads gh api issues/comments JSON (a list of pages from
--paginate --slurp, or one list) on stdin. Mode bad-post or duplicate-post.
Full comment bodies never leave this script (plan, Shared rules):
bad-post keeps only the parts its sensor matches, duplicate-post keeps a
sha256 of the body. A claude reply starts with a speaker tag, as
tools/secretary: [claude], [router], [Ln] or [Ln service]."""
import hashlib, json, re, sys

TAG = re.compile(r"^\s*\[(claude|router|L[1-4]( [a-z0-9-]+)?)\]", re.I)
FLAG = re.compile(r"(?:^|\s)--react\b")  # as sensors/bad-post
ASK = re.compile(r"<!--\s*ask:")
MARK = re.compile(r"^\s*\[claude\]\s*", re.I)
PLACEHOLDERS = {"reply", "why", "text", "..."}
CAPS = {9000, 10000, 20000, 60000}
TAIL = 100  # sensors/bad-post rule 0013 looks at len >= 100 and the end


def slim(body):
    """Only what sensors/bad-post matches: the --react flag, the ask
    marker, a placeholder reply, the last TAIL chars (cut mid-sentence)
    and a size-cap cut. The tail starts with '...' so it cannot start a
    false --react at ^."""
    if MARK.sub("", body).strip().strip("\"'") in PLACEHOLDERS:
        return body
    parts = []
    if FLAG.search(body):
        parts.append("--react")
    if ASK.search(body):
        parts.append("<!-- ask: -->")
    t = body.rstrip()
    if len(t) >= TAIL:
        tail = "..." + t[-TAIL:]
        if len(body) in CAPS and not re.search(r"[\w,;]$", tail):
            tail += " capcut"
        parts.append(tail)
    elif len(body) in CAPS:
        parts.append("." * TAIL + "capcut")
    return " ".join(parts)


def main():
    mode = sys.argv[1]
    data = json.load(sys.stdin)
    if data and isinstance(data[0], list):
        data = [c for page in data for c in page]
    rows = sorted(data, key=lambda c: (c["created_at"], c["id"]))
    out = []
    for c in rows:
        body = c["body"] or ""
        issue = int(c["issue_url"].rsplit("/", 1)[1])
        who = "claude" if TAG.match(body) else "user"
        if mode == "bad-post":
            out.append({"id": c["id"], "issue": issue, "author": who,
                        "body": slim(body) if who == "claude" else ""})
        elif who == "claude":
            out.append({"task": "issue-%d" % issue, "step": str(c["id"]),
                        "issue": issue, "id": c["id"],
                        "body": hashlib.sha256(body.encode()).hexdigest()})
    print(json.dumps(out if mode == "bad-post" else {"posts": out}))


try:
    main()
except (KeyError, ValueError, TypeError, IndexError, AttributeError):
    sys.exit(1)
