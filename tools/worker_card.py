"""worker_card: checks on a card before a worker takes it.

Plain code shared by route-start (at start time) and L2 dispatch (at
label time). #264, decision 0048; changed by #290, decision 0052.

refusal(issue, owner) -> "" if OK, else the reason.
  Only the author check: a card written by another login is
  untrusted input, so no worker runs it.
hint(issue, extra="") -> the first sensitive word, or "".
  A routing hint, never a refusal (0052, plan workers-do-all-work
  step 6): such a card should go to a worker that passed the exam,
  and its PR is graded first. The real guards stay elsewhere: the
  user's gsu yes for root work, and protected paths for the guards.
  issue: gh issue JSON with title, body, author (optional).
  Checks title + body + `extra` (the brief or plan text).
needs_browser(issue, extra="") -> True if the card needs the
  comms-app browser check (#993): its text names
  check-comms-app-browser, "browser check", the comms app UI, or a
  path under modules/comms-app/ (worker-notes #670: such changes
  run the check before push). The router keeps these cards off
  hosts with too little RAM for the check.
"""
import os
import re

MANAGER = "manager"
BLOCKED = "blocked"


def held_back(names):
    """#870: why a card is not for workers ("" = it is). THE one rule:
    the router (offer) and route-start (start) both call it, so they
    cannot drift. names: label names. No worker-ok needed (#830)."""
    if MANAGER in names:
        return MANAGER
    if BLOCKED in names:
        return BLOCKED
    return ""


DEPLOY = "deploy"


def deploy_worker():
    """#1210: the worker named in router config DEPLOY_WORKER, or ""
    (unset = no special routing, the old behaviour)."""
    return (os.environ.get("DEPLOY_WORKER") or "").strip()


def not_for(names, worker):
    """#1210 (plan deploy-agent A1): why `worker` may not take a card
    with label names `names` ("" = it may). A `deploy` card goes only
    to DEPLOY_WORKER. Shared by the router offer and route-start."""
    dw = deploy_worker()
    if dw and DEPLOY in names and worker != dw:
        return f"deploy card, only for {dw}"
    return ""


def deploy_first(cards, worker, names_of):
    """#1210: DEPLOY_WORKER sees `deploy` cards first (stable: the
    queue order is kept inside each group); other workers: unchanged."""
    dw = deploy_worker()
    if not dw or worker != dw:
        return list(cards)
    return sorted(cards, key=lambda x: DEPLOY not in names_of(x))


# whole words, any case. "rooted" or "tokenize" do not match.
SENSITIVE = [
    "sudo", "gsu", "as root", "root user", "/root", "/etc", "~/.ssh",
    ".env", "secret", "secrets", "api key", "password", "passwords",
    "publish", "public repo", "make public",
    "force push", "git push", "rm -rf", "chmod", "dnf", "systemctl",
    "curl | sh", "curl|sh", "P0", "urgent",
]
_RX = re.compile(r"(?<![\w./~-])(" + "|".join(re.escape(w) for w in SENSITIVE)
                 + r")(?![\w-])", re.I)


def card_text(issue):
    # title + body only: long threads mention "gsu" or "tokens" in
    # passing. Comments reach L2 (owner only), which judges them; its
    # brief is checked here via `extra`.
    return (issue.get("title") or "") + "\n" + (issue.get("body") or "")


def refusal(issue, owner):
    author = (issue.get("author") or {}).get("login")
    if author is not None and author != owner:
        return f"author {author} is not the owner"
    return ""


def hint(issue, extra=""):
    m = _RX.search(card_text(issue) + "\n" + (extra or ""))
    return m.group(1) if m else ""


# #993: the browser check (tools/check-comms-app-browser) needs RAM
_BROWSER_RX = re.compile(
    r"check-comms-app-browser|browser[ -]check|comms[ -]app[ -](?:ui|web ?page)\b"
    r"|modules/comms-app/", re.I)


def needs_browser(issue, extra=""):
    return bool(_BROWSER_RX.search(card_text(issue) + "\n" + (extra or "")))
