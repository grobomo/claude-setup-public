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
process_for(labels, root=None) -> Process or None (#1242, plan
  label-processes.md items 1, 3): the process file named by the
  card's label. Exactly one label with a file wins; none, two, or a
  bad file gives None (fail open, a "process: ..." line on stderr,
  never an exception). process_names(labels) lists every label that
  has a file, so a caller can refuse two (item 3).
process_rules(name, now_labels, root=None) -> dict single, first,
  held (#1242, item 5): held = Single and a card with that label is
  already in Now. Unknown or bad process: all False.
single_held(labels, now_labels, root=None) -> "" or why the card
  waits (#1243, item 5): its process is Single and a card with that
  label is in Now. Router offer and route-start both call it.
first_order(cards, names_of, waited_of, root=None) -> cards with
  First process cards moved ahead (#1243, item 5), but never past an
  ordinary card that waited FIRST_CAP_S (2 h) or more. Stable.
PROCESS_ROOT (env) overrides the tree the process files are read
  from (tests); default: this file's repo.
Process: a dict with name, version, use_when, single, first,
  sections (title -> text), text, hash (8 hex chars). Later cards
  call these two functions and never edit the parser.
"""
import hashlib
import os
import re
import sys

MANAGER = "manager"
BLOCKED = "blocked"


MOVED_MARK = "manager-cards-moved"


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.expanduser(
            "~/.local/state"), "claude-setup")


def manager_cards_moved():
    """#1708 (B9c): move-manager-cards wrote its done marker in the
    state dir, so the manager label no longer holds a card. Missing
    marker: the hold stays."""
    return os.path.isfile(os.path.join(state_dir(), MOVED_MARK))


def assigned_to(worker, n, names, state=None):
    """#4288: True if `worker` is assigned (STATE_DIR/ASSIGN/WORKER, or the
    retired PIN dir) to card n, or n carries assign-of-{that card}."""
    for sub in ("ASSIGN", "PIN"):  # retired-ok: PIN until migrated
        try:
            with open(os.path.join(state or state_dir(), sub, worker)) as f:
                a = f.read().strip().lstrip("#")
        except OSError:
            continue
        if a.isdigit() and (str(n) == a or f"assign-of-{a}" in names
                            or f"pin-of-{a}" in names):  # retired-ok
            return True
    return False


def held_back(names, assigned=False):
    """#870: why a card is not for workers ("" = it is). THE one rule:
    the router (offer) and route-start (start) both call it, so they
    cannot drift. names: label names. No worker-ok needed (#830).
    #4288 assigned=True: a fix or rebase run on the assigned worker's own
    PR is let through (the assign-step start already was); a plain card
    start never passes it."""
    if assigned:
        return ""
    if MANAGER in names and not manager_cards_moved():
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
    # #2405: a .md path in the module folder is docs only, no browser
    r"|modules/comms-app(?!/[\w./-]*\.md(?!\w))(?![\w-])", re.I)


def needs_browser(issue, extra=""):
    return bool(_BROWSER_RX.search(card_text(issue) + "\n" + (extra or "")))


# ---- processes (#1242, plan label-processes.md) ----
PROCESS_DIR = os.path.join("wiki", "processes")
SECTIONS = ("Steps", "Helpers", "Limits", "Evidence", "Done when")
_NAME = re.compile(r"^[a-z0-9][a-z0-9-]*$")


def _process_root(root):
    return root or os.environ.get("PROCESS_ROOT") or os.path.join(os.path.dirname(os.path.realpath(__file__)),
                                "..")


def _yes(v):
    return v.strip().lower().split(" ")[0] == "yes"


def parse_process(text, name):
    """Parse one process file; ValueError says what is wrong."""
    lines = text.splitlines()
    if not lines or lines[0].strip() != f"# Process: {name}":
        raise ValueError(f"first line must be '# Process: {name}'")
    head, sections, cur = {}, {}, None
    for ln in lines[1:]:
        if ln.startswith("## "):
            cur = ln[3:].strip()
            if cur in sections:
                raise ValueError(f"duplicate section {cur}")
            sections[cur] = []
        elif cur is not None:
            sections[cur].append(ln)
        else:
            m = re.match(r"(Version|Use when|Single|First):\s*(.*)$", ln)
            if m and m.group(1) not in head:
                head[m.group(1)] = m.group(2).strip()
    if not re.match(r"^[0-9]+$", head.get("Version", "").split(" ")[0]):
        raise ValueError("Version: needs a whole number")
    if not head.get("Use when"):
        raise ValueError("Use when: is empty or missing")
    for k in ("Single", "First"):
        v = head.get(k, "no").strip().lower().split(" ")[0]
        if v not in ("yes", "no"):
            raise ValueError(f"{k}: must be yes or no")
    for sec in SECTIONS:
        if sec not in sections:
            raise ValueError(f"missing section ## {sec}")
    return {
        "name": name,
        "version": int(head["Version"].split(" ")[0]),
        "use_when": head["Use when"],
        "single": _yes(head.get("Single", "no")),
        "first": _yes(head.get("First", "no")),
        "sections": {k: "\n".join(v).strip() for k, v in sections.items()},
        "text": text,
        "hash": hashlib.sha256(text.encode()).hexdigest()[:8],
    }


def _log(msg):
    print(f"process: {msg}", file=sys.stderr)


def load_process(name, root=None):
    """The parsed process `name`, or None (fail open, one log line)."""
    if not _NAME.match(name or ""):
        return None
    path = os.path.join(_process_root(root), PROCESS_DIR, name + ".md")
    if not os.path.isfile(path):
        return None
    try:
        with open(path, encoding="utf-8") as f:
            return parse_process(f.read(), name)
    except (OSError, ValueError) as e:
        _log(f"bad file {name}: {e}")
        return None


def process_names(labels, root=None):
    """Labels (sorted, unique) that have a process file, even a bad one."""
    d = os.path.join(_process_root(root), PROCESS_DIR)
    return sorted({n for n in labels or ()
                   if _NAME.match(n or "") and n != "README"
                   and os.path.isfile(os.path.join(d, n + ".md"))})


def process_for(labels, root=None):
    names = process_names(labels, root)
    if len(names) > 1:
        _log("two processes: " + ", ".join(names))
        return None
    return load_process(names[0], root) if names else None


def process_rules(name, now_labels, root=None):
    """Router rules from the file (item 5). now_labels: label names of
    the cards in Now, one entry per card."""
    p = load_process(name, root)
    if not p:
        return {"single": False, "first": False, "held": False}
    return {"single": p["single"], "first": p["first"],
            "held": p["single"] and name in list(now_labels or ())}


FIRST_CAP_S = 2 * 3600  # item 5: ordinary cards never starve


def single_held(labels, now_labels, root=None):
    """#1243: why a card with `labels` must wait ("" = it may start)."""
    p = process_for(labels, root)
    if p and process_rules(p["name"], now_labels, root)["held"]:
        return f"process {p['name']} is Single, a {p['name']} card is in Now"
    return ""


def first_order(cards, names_of, waited_of, root=None, cap_s=FIRST_CAP_S):
    """#1243: each First card moves up past ordinary cards that waited
    under cap_s; it stops behind another First card or an old one."""
    out = []  # (card, first)
    for c in cards:
        p = process_for(names_of(c), root)
        first = bool(p and p["first"])
        i = len(out)
        while first and i and not out[i - 1][1] and waited_of(out[i - 1][0]) < cap_s:
            i -= 1
        out.insert(i, (c, first))
    return [c for c, _ in out]


sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from part_of import PART_OF_RE as PART_OF  # noqa: E402  #4962


def open_parents(cards):
    """#655: {parent: [open sub-card numbers]}. A sub-card is an OPEN
    card whose title has "(part of #N)"; the match is the whole number
    (#63 never matches #636). The router and the planner (#2709) skip such a parent: its Plan
    lists every phase, so a worker would build what the sub-cards build."""
    out = {}
    for x in cards:
        if x.get("state") != "OPEN":
            continue
        for m in PART_OF.finditer(str(x.get("title") or "")):
            out.setdefault(int(m.group(1)), []).append(x["number"])
    return out


SPLIT_SPARE = 5  # #2731: split target = standby workers + this many spare cards; 5 per decision 0241


def split_supply(cards, p0, taken):
    """#2731: numbers of the startable Queued p0-of-N cards (#1568): open,
    Queued, labelled p0-of-{p0}, for workers (not manager, not blocked),
    not in `taken` (the routes table, plus cards freed this tick), and not
    a parent of an open sub-card. The router's split code and the planner
    both call it, so the planner cannot call a card startable that the
    router already routed."""
    parents = open_parents(cards)
    lab = f"p0-of-{p0}"
    return [x["number"] for x in cards
            if lab in x.get("labels", []) and x.get("state") == "OPEN"
            and x.get("status") == "Queued" and not held_back(x.get("labels", []))
            and x["number"] not in taken and x["number"] not in parents]


ASSIGN_SPARE = 2  # #3530: assign-of-N cards kept ready per assigned card


def assign_supply(cards, n, taken=()):
    """#3439: numbers of the startable Queued assign-of-N cards: open,
    Queued, labelled assign-of-{n}, for workers (not manager, not blocked),
    not in `taken`, and not a parent of an open sub-card."""
    parents = open_parents(cards)
    labs = (f"assign-of-{n}", f"pin-of-{n}")  # retired-ok: until relabelled
    return [x["number"] for x in cards
            if any(lab in x.get("labels", []) for lab in labs) and x.get("state") == "OPEN"
            and x.get("status") == "Queued" and not held_back(x.get("labels", []))
            and x["number"] not in taken and x["number"] not in parents]
