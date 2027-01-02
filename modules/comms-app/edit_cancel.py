"""#4248: EDIT: item-N and CANCEL: item-N reply lines. The receptionist
changes or withdraws a request it routed earlier, but only a secretary
item that (a) this chat routed and (b) is still 'waiting'. Anything
else is refused and the reply says why."""
import re
import sqlite3

TAG = re.compile(r"^[ \t]*(EDIT|CANCEL):[ \t]*item[- ]?(\d+)[ \t]*(.*?)$", re.M | re.I)
ANY = re.compile(r"^[ \t]*(ROUTE|EDIT|CANCEL|REMIND|REMIND-DONE):", re.M | re.I)
WHY = {"given": "the manager already has it", "taken": "the manager already has it",
       "done": "it is already closed", "deferred": "it is already closed"}


def parse(text):
    """[(verb, item_id, text)] for every EDIT/CANCEL line. The text of an
    EDIT is the rest of its line plus the lines up to the next tag."""
    out = []
    for m in TAG.finditer(text):
        rest = text[m.end():]
        nxt = ANY.search(rest)
        more = rest[:nxt.start()] if nxt else rest
        body = (m.group(3) + more).strip()
        out.append((m.group(1).upper(), int(m.group(2)), body))
    return out


def strip(text):
    """The reply without EDIT/CANCEL lines (EDIT text lines are kept off
    too: they run up to the next tag)."""
    keep, skip = [], False
    for ln in text.split("\n"):
        if TAG.match(ln):
            skip = True
            continue
        if ANY.match(ln):
            skip = False
        if not skip:
            keep.append(ln)
    return "\n".join(keep).strip()


def act(db_path, own_items, verb, iid, text, wrap, stamp):
    """Do one EDIT or CANCEL. Returns one reply line saying what happened.
    The UPDATE itself tests 'waiting', so a race cannot touch an item the
    manager took in between."""
    name = f"item {iid}"
    if iid not in own_items:
        return f"I did not change {name}: it was not routed from this chat."
    if verb == "EDIT" and not text:
        return f"I did not change {name}: the EDIT had no new text."
    try:
        c = sqlite3.connect(db_path, timeout=10)
        try:
            row = c.execute("SELECT status FROM items WHERE id=? AND kind='chat'",
                            (iid,)).fetchone()
            if not row:
                return f"I did not change {name}: it does not exist."
            if row[0] != "waiting":
                return f"I did not change {name}: {WHY.get(row[0], 'it is ' + row[0])}."
            if verb == "EDIT":
                cur = c.execute("UPDATE items SET body=? WHERE id=? AND status='waiting'",
                                (wrap(text), iid))
            else:
                cur = c.execute("UPDATE items SET status='deferred', closed_at=?, note=? "
                                "WHERE id=? AND status='waiting'",
                                (stamp, "cancelled by the user via the receptionist", iid))
            c.commit()
        finally:
            c.close()
    except sqlite3.Error as e:
        return f"I did not change {name}: database error ({type(e).__name__})."
    if not cur.rowcount:
        return f"I did not change {name}: the manager took it just now."
    return f"I {'updated' if verb == 'EDIT' else 'cancelled'} {name}."
