"""Promise recorder (#1769, plan rebuild-phase-4 step 10).

Reads a reply text for lines "Deadline: WHAT by HH:MM" and returns one promise per line.
Pure: no I/O, no clock. HH:MM is UTC, like the time banner (modules/runner/brief.py);
it means the next HH:MM at or after `now` (a promise made at 14:40 "by 14:30" is for tomorrow).
"""
import hashlib
import re

LINE = re.compile(r"^[ \t]*Deadline:[ \t]*(.+?)[ \t]+by[ \t]+(\d{1,2}):(\d{2})[ \t]*$",
                  re.IGNORECASE | re.MULTILINE)
NOTE_MAX = 200


def parse(text, now):
    """Return [{"note", "hhmm", "due_at", "digest"}] in text order. `digest` ignores `now`,
    so the same promise gets the same idempotency key on every pass."""
    out = []
    for m in LINE.finditer(text or ""):
        h, mi = int(m.group(2)), int(m.group(3))
        if h > 23 or mi > 59:
            continue
        note = m.group(1).strip()[:NOTE_MAX]
        day = int(now) - int(now) % 86400
        due = day + h * 3600 + mi * 60
        if due < int(now):
            due += 86400
        hhmm = "%02d:%02d" % (h, mi)
        digest = hashlib.sha256(("%s|%s" % (note, hhmm)).encode()).hexdigest()[:16]
        out.append({"note": note, "hhmm": hhmm, "due_at": due, "digest": digest})
    return out
