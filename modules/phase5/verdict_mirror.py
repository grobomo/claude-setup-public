"""Verdict mirror (rebuild Phase 5-12 part 2, #1875, part of #1728).

Plan: wiki/plans/rebuild-phase-5.md, Pair 2 and step 12.
When the hub verdict for a PR's head sha is ok, post it to GitHub as the
review "Manager: OK on SHA" that guard-protected-merge.py reads, through
the real outbox (modules/runner/outbox.py), so protected-path PRs and
human readers keep working until Phase 6.
  comment_text(sha, reason)   the review body (starts with "Manager: OK").
  mirror_verdict(...)         posts at most once; returns a word:
      "skipped"  review switch is not new (old, shadow, missing): nothing
                 written, checked at write time on every call
      "changes"  verdict is not ok: nothing posted
      "stale"    verdict sha is not the PR's current head: nothing posted
      else outbox.send's "posted"/"found"/"already" (replay = "already")
  gh_review_target(repo, n)   (post, lookup) through the gh CLI.
Not wired into any live unit: the manager flips the switch.
"""
import importlib.util
import json
import os
import re
import subprocess

_HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, *path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(_HERE, *path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


cutover = _load("cutover", "..", "cutover", "cutover.py")
outbox = _load("outbox", "..", "runner", "outbox.py")

PAIR = "review"
OK_PREFIX = "Manager: OK"  # the guard's OK_PREFIX; its test pins the pair
SHA = re.compile(r"[0-9a-f]{40}")


def comment_text(sha, reason=""):
    if not SHA.fullmatch(sha or ""):
        raise ValueError("sha must be 40 lowercase hex chars")
    reason = " ".join((reason or "").split())  # one line, no markup tricks
    return "%s on %s" % (OK_PREFIX, sha) + ("\n\n" + reason if reason else "")


def mirror_verdict(outbox_dir, pr, verdict, head, post, lookup, state=None):
    """verdict: {"sha", "verdict": "ok"|"changes", "reason"}; head: the PR's
    current head sha (the caller reads it from GitHub just before)."""
    if not cutover.is_new(PAIR, state):  # at write time, every call
        return "skipped"
    if verdict.get("verdict") != "ok":
        return "changes"
    sha = verdict.get("sha")
    if not SHA.fullmatch(sha or "") or sha != head:
        return "stale"
    return outbox.send(outbox_dir, "mirror-pr%d" % int(pr), "ok-" + sha,
                       comment_text(sha, verdict.get("reason")), post, lookup)


def gh_review_target(repo, number, gh="gh"):
    """(post, lookup): a COMMENT review on PR number via the gh CLI."""
    def post(body):
        subprocess.run([gh, "pr", "review", str(number), "--repo", repo,
                        "--comment", "--body", body],
                       check=True, capture_output=True, text=True)

    def lookup(body):
        r = subprocess.run([gh, "pr", "view", str(number), "--repo", repo,
                            "--json", "reviews"],
                           check=True, capture_output=True, text=True)
        return any(x.get("body") == body for x in json.loads(r.stdout).get("reviews", []))

    return post, lookup
