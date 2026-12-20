#!/usr/bin/env python3
"""guard-manager-ok.py - Claude Code PreToolUse hook (Bash), manager.

Denies a "Manager: OK on SHA" review (`gh pr review N ...`) when the
auto-review of the same PR and head says "[auto-review] changes"
(#1659: PR 1295 got an OK over a "changes" auto-review; the router
then treated it as reviewed). A rule in memory did not stop it.

Check: REVIEW_DIR (default STATE_DIR/auto-reviews, STATE_DIR default
~/.local/state/claude-setup) has pr-N-SHA12-*.md; line 1 of any of
them starts "[auto-review] changes" -> deny (exit 2), print the file
and its "Fixes:" lines.
Allow: no such file (manager PRs have none), an "ok" file, a body
with "overrides auto-review: REASON" (a deliberate disagreement), or
`gh pr review` only inside quoted text or a quoted heredoc (data, as
in guard-protected-merge.py). Unreadable hook input allows.
The body is read from the raw command (quotes, heredocs) and from a
-F/--body-file FILE when it can be read.
"""
import glob
import importlib.util
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
REVIEW = re.compile(r"(?<![\w.-])(?:\S*/)?gh\s+(?:-R\s+\S+\s+)?pr\s+"
                    r"review(?![\w-])([^;&|)`\n]*)")
OK_ON = re.compile(r"Manager: OK on ([0-9a-f]{7,40})")
OVERRIDE = re.compile(r"overrides auto-review:\s*\S")
CHANGES = "[auto-review] changes"
# Flags that take the next token as a value. -a/-c/-r (--approve,
# --comment, --request-changes) take none: a PR number after them is
# the PR (#1665: `--approve 1295` skipped the number, guard bypassed).
VALUE_FLAGS = {"-b", "--body", "-F", "--body-file", "-R", "--repo"}


def shell_text(command):
    """Command text with quoted data blanked (block-sudo-probes.py)."""
    p = os.path.join(HERE, "block-sudo-probes.py")
    spec = importlib.util.spec_from_file_location("bsp", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.shell_text(command)


def review_dir():
    state = os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")
    return os.environ.get("REVIEW_DIR") or os.path.join(
        state, "auto-reviews")


def reviews(command):
    """[(pr number, [body files])] for each real gh pr review."""
    out = []
    for m in REVIEW.finditer(shell_text(command)):
        toks = m.group(1).split()
        n, files = None, []
        for i, t in enumerate(toks):
            if t in ("-F", "--body-file") and i + 1 < len(toks):
                files.append(toks[i + 1])
            elif t.startswith("--body-file="):
                files.append(t.split("=", 1)[1])
            elif n is None and re.fullmatch(r"#?\d+", t) and (
                    i == 0 or toks[i - 1] not in VALUE_FLAGS):
                n = int(t.lstrip("#"))
        if n is not None:
            out.append((n, files))
    return out


def body_text(command, files, cwd):
    text = command
    for f in files:
        if f == "-":
            continue
        try:
            with open(os.path.join(cwd or ".", f), encoding="utf-8") as h:
                text += "\n" + h.read(200000)
        except OSError:
            pass
    return text


def blocker(n, sha):
    """Path and Fixes: lines of a 'changes' auto-review, else None."""
    pat = os.path.join(review_dir(), f"pr-{n}-{sha[:12]}*.md")
    for p in sorted(glob.glob(pat)):
        try:
            with open(p, encoding="utf-8") as h:
                lines = h.read().splitlines()
        except OSError:
            continue
        if lines and lines[0].startswith(CHANGES):
            fixes = [x for x in lines if x.lstrip().startswith("Fixes:")]
            return p, fixes
    return None


def main():
    try:
        data = json.load(sys.stdin)
        cmd = data.get("tool_input", {}).get("command", "")
        cwd = data.get("cwd") or None
    except Exception:
        return 0
    if not isinstance(cmd, str) or "Manager: OK" not in cmd \
            and "-F" not in cmd and "--body-file" not in cmd:
        return 0
    try:
        found = reviews(cmd)
    except Exception:
        return 0
    for n, files in found:
        body = body_text(cmd, files, cwd)
        if OVERRIDE.search(body):
            continue
        for sha in set(OK_ON.findall(body)):
            b = blocker(n, sha)
            if b:
                print(f"BLOCKED: Manager OK on PR {n} {sha[:12]}: the "
                      f"auto-review says changes ({b[0]}).", file=sys.stderr)
                for x in b[1]:
                    print("  " + x.strip(), file=sys.stderr)
                print("Fix it or send it back. To disagree on purpose, "
                      "add \"overrides auto-review: REASON\" to the "
                      "body (#1659).", file=sys.stderr)
                return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
