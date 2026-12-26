#!/usr/bin/env python3
"""Group watch, GitHub side (#2829): alert when beat comments go stale.

Each node edits its own comment on one issue; the comment body holds the
marker `<!-- beat:NODE -->`. The comment's updated_at is the beat time.
Env: GITHUB_TOKEN, GITHUB_REPOSITORY (OWNER/REPO), BEAT_ISSUE (number),
GRACE_MIN (default 45), GITHUB_API (default https://api.github.com),
GROUP_WATCH_NOW (epoch seconds, tests only).
Some stale: one alert issue per node (marker `<!-- deadman-key:group-NODE -->`).
All stale: one `group-all` alert. Fresh again: comment, then close.
A second run with the same state makes no new issue.
Every run (fresh or not) edits one comment `<!-- last-checked -->` on the beat
issue to "last checked AT" (created once; beats() ignores it, #3282).
"""
import calendar
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

KEY = "<!-- deadman-key:%s -->"
CHECKED = "<!-- last-checked -->"
NODE_NAME = re.compile(r"[a-z][a-z0-9-]{0,15}")  # #2849: a bad name never goes into an alert on GitHub


def call(method, url, token, obj=None):
    req = urllib.request.Request(
        url, method=method, data=None if obj is None else json.dumps(obj).encode(),
        headers={"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
                 "Content-Type": "application/json", "User-Agent": "group-watch"})
    try:
        with urllib.request.urlopen(req, timeout=15) as r:
            raw = r.read()
    except urllib.error.HTTPError as e:
        hint = " (check the token)" if e.code in (401, 403) else ""
        sys.exit("group-watch: %s %s: HTTP %d%s" % (method, url.split("?")[0].split("/repos/")[-1], e.code, hint))
    return json.loads(raw) if raw.strip() else None


def pages(url, token):
    for n in range(1, 11):
        items = call("GET", "%s%sper_page=100&page=%d" % (url, "&" if "?" in url else "?", n), token) or []
        yield from items
        if len(items) < 100:
            return


def epoch(ts):
    return calendar.timegm(time.strptime(ts, "%Y-%m-%dT%H:%M:%SZ"))


def beats(comments):
    """{node: newest updated_at epoch}"""
    out = {}
    for c in comments:
        m = re.search(r"<!-- beat:([A-Za-z0-9_.-]+) -->", c.get("body") or "")
        if m and NODE_NAME.fullmatch(m.group(1)):
            out[m.group(1)] = max(out.get(m.group(1), 0), epoch(c["updated_at"]))
    return out


def mark_checked(api, repo, issue, comments, now, token):
    """Edit the one last-checked comment, or create it if none exists yet."""
    body = "last checked %s\n\n%s" % (time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now)), CHECKED)
    old = next((c for c in comments if CHECKED in (c.get("body") or "")), None)
    if old:
        call("PATCH", "%s/repos/%s/issues/comments/%d" % (api, repo, old["id"]), token, {"body": body})
    else:
        call("POST", "%s/repos/%s/issues/%s/comments" % (api, repo, issue), token, {"body": body})


def main():
    token = os.environ["GITHUB_TOKEN"]
    repo = os.environ["GITHUB_REPOSITORY"]
    issue = os.environ["BEAT_ISSUE"]
    grace = int(os.environ.get("GRACE_MIN", "45")) * 60
    api = os.environ.get("GITHUB_API", "https://api.github.com").rstrip("/")
    now = int(os.environ.get("GROUP_WATCH_NOW") or time.time())
    base = "%s/repos/%s/issues" % (api, repo)
    comments = list(pages("%s/%s/comments" % (base, issue), token))
    seen = beats(comments)
    if not seen:
        sys.exit("group-watch: no beat comment on issue %s (wrong issue?)" % issue)
    stale = sorted(n for n, t in seen.items() if now - t > grace)
    if len(stale) == len(seen):
        want = {"group-all": "Group watch: whole group down, no beat for %d min" % (grace // 60)}
    else:
        want = {"group-" + n: "Group watch: node %s silent for over %d min" % (n, grace // 60) for n in stale}
    open_keys = {}
    for it in pages(base + "?state=open", token):
        m = re.search(r"<!-- deadman-key:(group-[A-Za-z0-9_.-]+) -->", it.get("body") or "")
        if m and "pull_request" not in it and (m.group(1) == "group-all" or NODE_NAME.fullmatch(m.group(1)[4:])):
            open_keys.setdefault(m.group(1), it["number"])
    for key, text in sorted(want.items()):
        if key not in open_keys:
            call("POST", base, token, {"title": text, "body": text + "\n\n" + KEY % key})
            print("alert " + key)
    for key, num in sorted(open_keys.items()):
        if key not in want:
            call("POST", "%s/%d/comments" % (base, num), token, {"body": "Beat is fresh again."})
            call("PATCH", "%s/%d" % (base, num), token, {"state": "closed"})
            print("recovered " + key)
    mark_checked(api, repo, issue, comments, now, token)


if __name__ == "__main__":
    main()
