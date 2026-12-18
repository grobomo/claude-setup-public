#!/usr/bin/env python3
"""guard-protected-merge.py - Claude Code PreToolUse hook (Bash), manager.

Denies a hand `gh pr merge N` of a PR that touches a protected path
(tools/check-protected-paths, i.e. .github/CODEOWNERS of this tree)
unless the PR's HEAD commit has a review whose body starts with
"Manager: OK". PR 360 was merged by hand and skipped the gate (#578).
Decision 0068: the manager may merge protected PRs, after review; the
user's gate is the gsu run.
#716: even with the OK, a raw `gh pr merge` of a protected PR is
denied: tools/hand-merge-pr N does the same checks (it imports check()
from here), merges, and runs `board verify`, which a raw merge skipped.
A PR comment with "<!-- manager: changes -->" newer than the newest
such OK cancels it (#709: PR 489 was merged after a send-back).

Fail closed: when a `gh pr merge` is found and anything needed for the
check fails (no PR named, gh error, checker missing or rc 2), deny.
Commands without `gh pr merge` in command text are not touched (text
inside quotes or quoted heredocs is data, as in block-sudo-probes.py).

Input: hook JSON on stdin. Exit 2 = deny; stderr is shown to Claude.
Exit 0 = allow. Unreadable hook input allows (never break normal work).
"""
import importlib.util
import json
import os
import re
import subprocess
import sys
import time
from datetime import datetime

HERE = os.path.dirname(os.path.realpath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
CHECKER = os.path.join(ROOT, "tools", "check-protected-paths")
OK_PREFIX = "Manager: OK"
# Send-back marker (route-act, deny-raw-gh-comment.py, route-prs).
SENT_BACK = "<!-- manager: changes -->"
# Total time budget for all gh calls of one hook run. The hook entry
# has "timeout": 60 (install-continuous-work.sh). A PreToolUse hook
# that times out does NOT block the tool call, so we must deny
# ourselves before that: budget < hook limit (#602).
BUDGET = 45
_deadline = [None]

# `gh pr merge` where a command can start (path to gh allowed).
MERGE = re.compile(r"(?<![\w.-])(?:\S*/)?gh\s+pr\s+merge(?![\w-])"
                   r"([^;&|)`\n]*)")
# options of gh pr merge that take a value (gh pr merge --help)
VALUED = {"-b", "--body", "-F", "--body-file", "-t", "--subject",
          "-A", "--author-email", "--match-head-commit", "-R", "--repo"}
URL_REPO = re.compile(r"https://github\.com/([\w.-]+/[\w.-]+)/pull/\d+")


class Deny(Exception):
    pass


def remaining():
    """Seconds left in the budget; Deny when it is used up."""
    left = _deadline[0] - time.monotonic()
    if left <= 0:
        raise Deny(f"time budget ({BUDGET} s) ran out")
    return left


def shell_text(command):
    """Command text with quoted data blanked (block-sudo-probes.py)."""
    p = os.path.join(HERE, "block-sudo-probes.py")
    spec = importlib.util.spec_from_file_location("bsp", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.shell_text(command)


def merges(command):
    """[(selector or None, repo or None)] for each gh pr merge."""
    out = []
    for m in MERGE.finditer(shell_text(command)):
        sel = repo = None
        toks = m.group(1).split()
        i = 0
        while i < len(toks):
            t = toks[i]
            name = t.split("=", 1)[0]
            if name in VALUED:
                val = t.split("=", 1)[1] if "=" in t else (
                    toks[i + 1] if i + 1 < len(toks) else "")
                if name in ("-R", "--repo"):
                    repo = val
                i += 1 if "=" in t else 2
                continue
            if not t.startswith("-") and sel is None:
                sel = t
            i += 1
        out.append((sel, repo))
    return out


def gh(args, cwd):
    try:
        t = remaining()
        r = subprocess.run(["gh", *args], capture_output=True, text=True,
                           cwd=cwd, timeout=t)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise Deny(f"cannot run gh: {e}")
    if r.returncode:
        raise Deny(f"gh {' '.join(args[:2])} failed: "
                   + r.stderr.strip()[:160])
    try:
        return json.loads(r.stdout or "null")
    except ValueError:
        raise Deny(f"gh {' '.join(args[:2])}: output is not JSON")


def when(ts):
    """ISO 8601 GitHub time -> aware datetime; Deny if unreadable."""
    try:
        return datetime.fromisoformat(ts.replace("Z", "+00:00"))
    except (AttributeError, TypeError, ValueError):
        raise Deny(f"unreadable time {ts!r} on a review or comment")


def patch_id(base_ref, commit, cwd):
    """patch-id of the PR's own change on `commit` (diff from its
    merge-base with main); None on any git error."""
    try:
        mb = subprocess.run(["git", "merge-base", commit, base_ref],
                            capture_output=True, text=True, cwd=cwd,
                            timeout=remaining())
        if mb.returncode or not mb.stdout.strip():
            return None
        d = subprocess.run(["git", "diff", mb.stdout.strip(), commit],
                           capture_output=True, text=True, cwd=cwd,
                           timeout=remaining())
        if d.returncode or not d.stdout:
            return None
        p = subprocess.run(["git", "patch-id", "--verbatim"], input=d.stdout,
                           capture_output=True, text=True, cwd=cwd,
                           timeout=remaining())
    except (OSError, subprocess.TimeoutExpired):
        return None
    out = p.stdout.split()
    return out[0] if p.returncode == 0 and out else None


def carries(old, head, cwd):
    """#1334: True if the PR's change on `old` equals the one on `head`
    (same git patch-id against current main). Fail closed: any git
    error, missing commit or different id is False."""
    if not re.fullmatch(r"[0-9a-f]{40}", old or ""):
        return False
    try:
        f = subprocess.run(["git", "fetch", "-q", "origin", "main", old, head],
                           capture_output=True, text=True, cwd=cwd,
                           timeout=remaining())
    except (OSError, subprocess.TimeoutExpired):
        return False
    if f.returncode:
        return False
    a = patch_id("origin/main", old, cwd)
    return a is not None and a == patch_id("origin/main", head, cwd)


def check(sel, repo, cwd):
    """Raise Deny(reason) if a merge of this PR is not allowed.
    Returns (number, protected): protected is True when the PR touches
    a protected path (and so has a valid OK review on its head)."""
    if not sel or not re.fullmatch(r"[\w./:#-]+", sel):
        raise Deny("name the PR: gh pr merge NUMBER (a literal number)")
    view = ["pr", "view", sel, "--json", "number,url,headRefOid"]
    if repo:
        view += ["-R", repo]
    pr = gh(view, cwd) or {}
    n, head = pr.get("number"), pr.get("headRefOid") or ""
    m = URL_REPO.match(pr.get("url") or "")
    if not isinstance(n, int) or not m \
            or not re.fullmatch(r"[0-9a-f]{40}", head):
        raise Deny(f"cannot read PR {sel} (number, url, head)")
    api = f"repos/{m.group(1)}/pulls/{n}"
    # A rename lists both names, else moving a guard away hides it.
    pages = gh(["api", "--paginate", "--slurp", f"{api}/files"], cwd)
    files = [f.get(k) for p in pages or [] for f in p
             for k in ("filename", "previous_filename") if f.get(k)]
    if not files:
        raise Deny(f"PR {n} lists no files")
    if not os.access(CHECKER, os.X_OK):
        raise Deny("tools/check-protected-paths is missing")
    try:
        r = subprocess.run([CHECKER], input="\n".join(files) + "\n",
                           capture_output=True, text=True,
                           timeout=remaining())
    except (OSError, subprocess.TimeoutExpired) as e:
        raise Deny(f"cannot run check-protected-paths: {e}")
    if r.returncode == 0:
        return n, False
    if r.returncode != 1:
        raise Deny(f"check-protected-paths failed (rc {r.returncode})")
    hits = [x.split(": ", 1)[-1] for x in r.stdout.splitlines()]
    reviews = gh(["api", "--paginate", "--slurp", f"{api}/reviews"], cwd)
    ok_reviews = [(when(rv.get("submitted_at")), rv.get("commit_id") or "")
                  for p in reviews or [] for rv in p
                  if (rv.get("body") or "").lstrip().startswith(OK_PREFIX)]
    exact = [t for t, c in ok_reviews if c == head]
    carried = None
    if not exact:
        # #1334: an OK on an older commit counts when the PR's own
        # change is the same (only main under it moved).
        for t, c in sorted(ok_reviews, reverse=True):
            if c != head and carries(c, head, cwd or ROOT):
                carried = t
                print(f"OK carried from {c[:7]} (same patch-id)",
                      file=sys.stderr)
                break
    oks = exact or ([carried] if carried else [])
    if oks:
        ok_at = max(oks)
        # A send-back after the OK cancels it (#709, PR 489).
        cs = gh(["api", "--paginate", "--slurp",
                 f"repos/{m.group(1)}/issues/{n}/comments"], cwd)
        for p in cs or []:
            for c in p:
                if SENT_BACK in (c.get("body") or "") and \
                        when(c.get("created_at")) > ok_at:
                    raise Deny(f"PR {n} was sent back after the OK "
                               f"({c.get('html_url') or 'comment'}). "
                               f"Fix, or post a new OK review.")
        return n, True
    raise Deny(f"PR {n} touches protected paths ({', '.join(hits[:3])}). "
               f"Review it, then post a PR review starting "
               f"\"{OK_PREFIX}\" on head {head[:7]}, then merge "
               f"(decision 0068, #578). A new push needs a new OK.")


def main():
    try:
        data = json.load(sys.stdin)
        cmd = data.get("tool_input", {}).get("command", "")
        cwd = data.get("cwd") or None
    except Exception:
        return 0
    if not isinstance(cmd, str) or "merge" not in cmd:
        return 0
    _deadline[0] = time.monotonic() + BUDGET
    try:
        for sel, repo in merges(cmd):
            n, protected = check(sel, repo,
                                 cwd if cwd and os.path.isdir(cwd) else None)
            if protected:
                # #716: a raw merge skips `board verify`.
                raise Deny(f"PR {n} touches protected paths and is OK'd; "
                           f"merge it with tools/hand-merge-pr {n} "
                           f"(it merges, then moves the card to Verify)")
    except Deny as e:
        print(f"BLOCKED: hand merge: {e}", file=sys.stderr)
        return 2
    except Exception as e:  # fail closed on any bug once a merge is seen
        print(f"BLOCKED: hand merge: check failed ({e})", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
