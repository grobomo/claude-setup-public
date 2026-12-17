"""gsu_review: data side of the swipe review of gsu steps (#563).

The app only PICKS steps: this module reads wiki/queue/N.steps for
display and keeps the user's answers. It never runs or validates a
step; the real gate is still `approval-queue plan` + `gsu` + a typed
"yes" in the terminal (plan wiki/plans/563-swipe-review.md).
`approval-queue plan` reads the answers only to LEAVE OUT steps the
user denied or questioned (#563 (c)); an answer never adds a step.
"""
import hashlib, json, os, re, tempfile, time

DECISIONS = ("approve", "deny", "question")
NOT_RUN = ("deny", "question")  # #563 (c): left out of the gsu batch


def step_id(n, k, cmd):
    """N:K:SHA8 of the stripped command (the deck and approval-queue)."""
    return f"{n}:{k}:{hashlib.sha256(cmd.strip().encode()).hexdigest()[:8]}"
ID = re.compile(r"[0-9]{1,9}:[0-9]{1,3}:[0-9a-f]{8}")


def parse_steps(n, text):
    """[{id, n, k, title, cmd}] for card n from the text of N.steps.
    id = N:K:SHA8 of the command, so an edited step is a new step and
    an old answer never carries over to it. Comment lines, blank lines
    and non-ASCII characters in the title are left out. Shared with
    `approval-queue steps` so the deck and the queue show the same ids."""
    lines = text.splitlines()
    title = ""
    if lines and lines[0].startswith("# "):
        title = re.sub(r"[^A-Za-z0-9 ._,:-]", "", lines[0][2:])[:80]
    out, k = [], 0
    for x in lines:
        x = x.strip()
        if not x or x.startswith("#"):
            continue
        k += 1
        out.append({"id": step_id(n, k, x), "n": n, "k": k,
                    "title": title or "(no title)", "cmd": x})
    return out


def read_steps(queue_dir, cards):
    """parse_steps for each card's N.steps in QUEUE_DIR, lowest number
    first. A missing or non-ASCII file is left out."""
    out = []
    for n in sorted(set(cards)):
        try:
            with open(os.path.join(queue_dir, f"{n}.steps"), encoding="ascii") as f:
                out += parse_steps(n, f.read())
        except (OSError, UnicodeError):
            continue
    return out


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
        if isinstance(d, dict) and isinstance(d.get("steps"), dict):
            return d
    except (OSError, ValueError):
        pass
    return {"steps": {}, "plan": None}


def save(path, d):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
    with os.fdopen(fd, "w", encoding="utf-8") as o:
        json.dump(d, o)
    os.replace(tmp, path)  # mkstemp makes mode 600


def answers(d, steps):
    """Answers that still match a step of the current plan."""
    ids = {s["id"] for s in steps}
    return {k: v for k, v in d["steps"].items() if k in ids}


def decide(d, steps, sid, decision, now=None):
    """Record one answer; returns the step. ValueError on a bad id or
    decision. Any change drops an earlier plan approval."""
    s = next((x for x in steps if x["id"] == sid), None)
    if s is None or decision not in DECISIONS:
        raise ValueError("bad step or decision")
    d["steps"][sid] = {"d": decision, "at": int(now or time.time())}
    d["plan"] = None
    return s


def plan_hash(steps):
    return hashlib.sha256("\n".join(s["id"] for s in steps).encode()).hexdigest()[:16]


def blockers(d, steps):
    """Steps that stop the plan approval: denied, questioned or not
    yet approved. Empty = the last card may approve the plan."""
    a = d["steps"]
    return [s["id"] for s in steps if a.get(s["id"], {}).get("d") != "approve"]


def approve_plan(d, steps, now=None):
    """Mark the plan approved. ValueError if there are no steps or any
    step is not approved. The approval is bound to this step list."""
    if not steps:
        raise ValueError("no steps")
    if blockers(d, steps):
        raise ValueError("a step is not approved")
    d["plan"] = {"hash": plan_hash(steps), "at": int(now or time.time())}
    return d["plan"]


def not_run(d):
    """Ids the user denied or questioned (#563 (c)): `approval-queue
    plan` leaves these steps out; every other step still runs. Only an
    exact id matches, so an edited step (new SHA8) is not skipped."""
    return {k for k, v in d["steps"].items()
            if isinstance(v, dict) and v.get("d") in NOT_RUN}


def runnable(d, steps):
    """The steps a batch runs: all but the denied or questioned ones.
    approve_plan stays all-or-nothing; this is the step-level filter."""
    skip = not_run(d)
    return [s for s in steps if s["id"] not in skip]
