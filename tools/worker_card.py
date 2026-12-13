"""worker_card: can a worker take this card without me? (#264, decision 0048)

Plain-code check shared by route-start (at start time) and L1
dispatch (at label time). It can only say no: the real bounds are the
worker's own user (no tokens of mine), its fixed rules, and my PR
review + tools/ship.

refusal(issue, owner, extra="") -> "" if OK, else the reason.
  issue: gh issue JSON with title, body, comments, author (optional).
  Checks title + body + `extra` (the brief or plan text).
"""
import re

# whole words, any case. "rooted" or "tokenize" do not match.
DENY = [
    "sudo", "gsu", "as root", "root user", "/root", "/etc", "~/.ssh",
    ".env", "secret", "secrets", "api key", "password", "passwords",
    "publish", "public repo", "make public",
    "force push", "git push", "rm -rf", "chmod", "dnf", "systemctl",
    "curl | sh", "curl|sh", "P0", "urgent",
]
_RX = re.compile(r"(?<![\w./~-])(" + "|".join(re.escape(w) for w in DENY)
                 + r")(?![\w-])", re.I)


def card_text(issue):
    # title + body only: long threads mention "gsu" or "tokens" in
    # passing. Comments reach L1 (owner only), which judges them; its
    # brief is checked here via `extra`.
    return (issue.get("title") or "") + "\n" + (issue.get("body") or "")


def refusal(issue, owner, extra=""):
    author = (issue.get("author") or {}).get("login")
    if author is not None and author != owner:
        return f"author {author} is not the owner"
    m = _RX.search(card_text(issue) + "\n" + (extra or ""))
    if m:
        return f"mentions '{m.group(1)}' (needs me)"
    return ""
