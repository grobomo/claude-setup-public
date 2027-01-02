#!/usr/bin/env python3
"""Manager watch list (#4747, plan wiki/plans/manager-watch-list.md).

Shared sticky notes for open problems the manager keeps an eye on after
delegating them. One JSON file per note in DIR:
  MANAGER_WATCH_DIR (a setgid group dir both manager accounts can write,
  e.g. mode 2770), else STATE_DIR/manager-watch (one account only).
Note fields: id, quote, at (time of the quote), owner (dl- key or #N),
check (shell command; exit 0 = problem solved), every (minutes),
next (epoch of the next check), by (account), t (opened), last (last
check result), closed (epoch or absent), evidence (kept output path).
Writes go to a temp file in DIR, then os.replace (atomic on one file
system), mode 0660, so a reader never sees half a note and either
account can update a note the other wrote. No GitHub calls.
A note closes only when its check exits 0; the kept output
(tools/keep-output, as tools/follow-up uses) is its evidence.
"""
import getpass
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))


def store():
    d = os.environ.get("MANAGER_WATCH_DIR")
    if not d:
        st = os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")
        d = os.path.join(st, "manager-watch")
    return d


def _write(note):
    d = store()
    os.makedirs(d, mode=0o2770, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".tmp-")
    with os.fdopen(fd, "w") as f:
        json.dump(note, f, sort_keys=True)
    os.chmod(tmp, 0o660)
    os.replace(tmp, os.path.join(d, note["id"] + ".json"))


def notes():
    d = store()
    out = []
    try:
        names = sorted(os.listdir(d))
    except OSError:
        return out
    for n in names:
        if n.startswith("w-") and n.endswith(".json"):
            try:
                with open(os.path.join(d, n)) as f:
                    out.append(json.load(f))
            except (OSError, ValueError):
                pass
    return out


def open_notes(now=None):
    """Open notes, overdue first, then by next check time."""
    now = time.time() if now is None else now
    o = [n for n in notes() if not n.get("closed")]
    return sorted(o, key=lambda n: (n.get("next", 0) > now, n.get("next", 0)))


def add(quote, at, owner, check, every=60, now=None):
    now = int(time.time() if now is None else now)
    nid = "w-" + hashlib.sha1((owner + "\0" + quote).encode()).hexdigest()[:8]
    for n in notes():
        if not n.get("closed") and (n["id"] == nid or (
                n.get("owner") == owner and n.get("check") == check)):
            return n["id"]  # same problem already watched (#4988: same owner+check)
    _write({"id": nid, "quote": quote, "at": at, "owner": owner, "check": check,
            "every": int(every), "next": now + int(every) * 60, "by": getpass.getuser(),
            "t": now, "last": ""})
    return nid


def run_check(note, now=None):
    """Run the note's check once; close on exit 0 with kept evidence."""
    now = int(time.time() if now is None else now)
    keep = os.environ.get("WATCH_KEEP_CMD") or os.path.join(ROOT, "tools", "keep-output")
    p = subprocess.run([keep, "bash", "-c", note["check"]], stdout=subprocess.PIPE,
                       stderr=subprocess.DEVNULL, text=True, timeout=120, cwd=ROOT)
    ev = (p.stdout.strip().splitlines() or [""])[-1]
    note["last"] = "%s exit %d" % (time.strftime("%Y-%m-%d %H:%M", time.localtime(now)), p.returncode)
    note["evidence"] = ev
    if p.returncode == 0 and ev and os.path.isfile(ev):
        note["closed"] = now
    else:
        note["next"] = now + int(note.get("every", 60)) * 60
    _write(note)
    return bool(note.get("closed"))


def line(n, now=None):
    now = time.time() if now is None else now
    late = int((now - n.get("next", 0)) // 60)
    when = ("OVERDUE %d min" % late) if late >= 0 else ("next in %d min" % -late)
    return '%s [%s] %s (%s, by %s): "%s" -- check: %s%s' % (
        n["id"], n.get("owner"), when, n.get("at"), n.get("by"),
        " ".join(str(n.get("quote", "")).split())[:160], n.get("check"),
        (" (last: %s)" % n["last"]) if n.get("last") else "")


def stop_reason(now=None):
    """Stop-hook text while a note's check is overdue, else ''."""
    try:
        now = time.time() if now is None else now
        late = [n for n in open_notes(now) if n.get("next", 0) <= now]
    except Exception:  # fail open, like the rest of the Stop hook
        return ""
    if not late:
        return ""
    return ("WATCH LIST: %d open problem(s) past their check time (#4747). Run "
            "tools/manager-watch check ID for each; a note closes only when its "
            "check passes. Still broken: follow up with the owner.\n" % len(late)
            + "\n".join(line(n, now) for n in late[:10]))


def short_line(n, now=None):
    """#4988: one compact line, at most ~110 chars: ID OWNER OVERDUE|next QUOTE(60)."""
    now = time.time() if now is None else now
    late = int((now - n.get("next", 0)) // 60)
    when = ("OVERDUE %dm" % late) if late >= 0 else ("in %dm" % -late)
    st = (" [%s]" % n["stage"]) if n.get("stage") else ""
    return "%s %s %s%s: %s" % (n["id"], n.get("owner"), when, st,
                               " ".join(str(n.get("quote", "")).split())[:60])


def due_notes(now=None):
    now = time.time() if now is None else now
    return [n for n in open_notes(now) if n.get("next", 0) <= now]


def dedupe(now=None):
    """#4988: close older twins (same owner and check) of the first open
    note; returns the closed ids. The twin's evidence says what it was."""
    now = int(time.time() if now is None else now)
    seen, out = {}, []
    for n in sorted(open_notes(now), key=lambda x: x.get("t", 0)):
        k = (n.get("owner"), n.get("check"))
        if k in seen:
            n["closed"], n["evidence"] = now, "duplicate of " + seen[k]
            _write(n)
            out.append(n["id"])
        else:
            seen[k] = n["id"]
    return out


def midturn_text(now=None, limit=3):
    """#4988: 'WATCH: N due: ID OWNER QUOTE(60); ...' or '' (nothing due)."""
    now = time.time() if now is None else now
    late = due_notes(now)
    if not late:
        return ""
    return "WATCH: %d due: %s. Run tools/manager-watch check ID." % (
        len(late), "; ".join("%s %s %s" % (n["id"], n.get("owner"),
                                           " ".join(str(n.get("quote", "")).split())[:60])
                             for n in late[:limit]))
