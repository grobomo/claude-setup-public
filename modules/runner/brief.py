"""Brief builder for a runner run (rebuild Phase 4-1, #1764).

Pure function: data in, text out. No hub calls, no clock reads, no files,
so a test needs no process. The caller (run-task, step 2) gathers the data.

Section order is fixed (SECTIONS, pinned by a test):
  1 banner    time banner, first (master 6.2): five fields
  2 task      task and role rules, then one 'overlap' line per other open
              card that shares a file with this card (#4326)
  3 messages  messages not yet seen
  4 handoff   last handoff and SESSION_STATE
  5 journal   last 5 journal entries, oldest dropped first when too big

Text that came from GitHub, users or logs is untrusted: it sits inside a
DATA block and the model is told it is data, not instructions.
"""

SECTIONS = ("banner", "task", "messages", "handoff", "journal")
JOURNAL_KEEP = 5
JOURNAL_MAX_CHARS = 24000  # about 6k tokens at 4 chars per token
DATA_OPEN = "<<<UNTRUSTED-DATA"
DATA_CLOSE = "UNTRUSTED-DATA>>>"


def _hhmm(ts):
    s = int(ts) % 86400
    return "%02d:%02d" % (s // 3600, s % 3600 // 60)


def _mins(sec):
    return int(sec) // 60


def banner(now, deadline=None, promises=(), oldest_user_item_at=None):
    """The time banner: now, deadline, time left, open promises, user wait.

    All five fields always appear; an unknown value says so plainly.
    """
    if deadline is None:
        due, left = "none", "no deadline"
    else:
        due = _hhmm(deadline)
        d = int(deadline) - int(now)
        left = "%d min left" % _mins(d) if d >= 0 else "%d min OVERDUE" % _mins(-d)
    if promises:
        prom = "%d (%s)" % (len(promises), "; ".join(str(p) for p in promises))
    else:
        prom = "0"
    if oldest_user_item_at is None:
        wait = "none waiting"
    else:
        wait = "%d min" % _mins(max(0, int(now) - int(oldest_user_item_at)))
    return "\n".join([
        "== TIME BANNER ==",
        "Now: %s (epoch %d)" % (_hhmm(now), int(now)),
        "Task deadline: " + due,
        "Time left: " + left,
        "Open promises: " + prom,
        "Oldest user item waiting: " + wait,
    ])


def data_block(label, text):
    """Wrap untrusted text. A closing marker inside it is defanged so the
    text cannot end the block early."""
    safe = str(text).replace(DATA_CLOSE, "UNTRUSTED-DATA-END")
    return "%s %s\n%s\n%s" % (DATA_OPEN, label, safe, DATA_CLOSE)


def _entry_text(e):
    return "[%s %s] %s" % (_hhmm(e.get("at", 0)), e.get("type", "?"), e.get("text", ""))


def journal_section(entries, max_chars=JOURNAL_MAX_CHARS, keep=JOURNAL_KEEP):
    """Newest `keep` entries, oldest first in the output. If the text is over
    max_chars, the oldest entries go first, and the section says how many."""
    ents = sorted(entries, key=lambda e: e.get("at", 0))
    dropped = max(0, len(ents) - keep)
    ents = ents[len(ents) - min(keep, len(ents)):]
    while ents and len("\n".join(_entry_text(e) for e in ents)) > max_chars:
        ents = ents[1:]
        dropped += 1
    body = "\n".join(_entry_text(e) for e in ents) or "(no entries)"
    head = "== JOURNAL (last %d) ==" % keep
    if dropped:
        head += "\nTRUNCATED: %d older entries dropped, newest kept." % dropped
    return head + "\n" + data_block("journal", body)


def read_assignments(db=None, tool=None):
    """Rows from the one shared reader tools/assignment.py (decision 0124),
    read-only. Returns (rows, None), or (None, WHY) when it cannot read.
    Never raises: a failed read must not stop the run (#4326)."""
    import importlib.util
    import os
    tool = tool or os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "..", "tools", "assignment.py")
    try:
        spec = importlib.util.spec_from_file_location("assignment", tool)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        c = mod.connect(db)
        try:
            return mod.assignment(c, hb={}), None
        finally:
            c.close()
    except Exception as e:  # any failure: say why, go on
        return None, "%s: %s" % (type(e).__name__, e)


def overlap_lines(card, files, rows, card_files):
    """One 'overlap' line per other card in `rows` whose files (from
    card_files) share a path with `files`. Sorted by card."""
    mine = set(files or ())
    out = {}
    for w, c, state, _since in rows or ():
        if c is None or c == card or c in out:
            continue
        shared = sorted(mine & set(card_files.get(c) or ()))
        if shared:
            out[c] = "overlap: #%s (%s, %s) also touches %s" % (
                c, w, state, ", ".join(shared))
    return [out[c] for c in sorted(out)]


def assignment_text(d, task):
    if d.get("assignments_error"):
        return "assignments: not read (%s)" % d["assignments_error"]
    if d.get("assignments") is None:
        return None
    lines = overlap_lines(task.get("card"), task.get("files"),
                          d["assignments"], d.get("card_files") or {})
    return data_block("assignments", "\n".join(lines) or "overlap: none")


def build_brief(d, journal_max_chars=JOURNAL_MAX_CHARS):
    """d keys: now, deadline, promises, oldest_user_item_at, task (dict with
    id, title), role_rules (trusted text), messages (list of dicts with
    from, body), handoff (dict with summary), session_state (text),
    journal (list of dicts with at, type, text), assignments (rows from
    read_assignments), assignments_error (its WHY), card_files ({card:
    [paths]}); task may hold card (number) and files. Missing keys are fine."""
    task = d.get("task") or {}
    msgs = d.get("messages") or []
    ho = d.get("handoff") or {}
    parts = {}
    parts["banner"] = banner(d["now"], d.get("deadline"),
                             d.get("promises") or (), d.get("oldest_user_item_at"))
    parts["task"] = "\n".join([
        "== TASK %s ==" % task.get("id", "?"),
        "Role rules:",
        d.get("role_rules") or "(none)",
        data_block("task title", task.get("title", "")),
    ] + [x for x in [assignment_text(d, task)] if x])
    parts["messages"] = "== NEW MESSAGES (%d) ==\n%s" % (len(msgs), data_block(
        "messages",
        "\n".join("from %s: %s" % (m.get("from", "?"), m.get("body", "")) for m in msgs)
        or "(none)"))
    parts["handoff"] = "== LAST HANDOFF AND SESSION_STATE ==\n" + data_block(
        "handoff", "Handoff: %s\nSESSION_STATE: %s" % (
            ho.get("summary") or "(none)", d.get("session_state") or "(none)"))
    parts["journal"] = journal_section(d.get("journal") or [], journal_max_chars)
    return "\n\n".join(parts[s] for s in SECTIONS) + "\n"
