"""Mark deadline-late hub messages read once their deadline is over (#2729).

Usage: python3 -I mark_late_read.py [--dry-run]
Reads GET /messages?to=user&unread=1, keeps type deadline-late, takes the
deadline id from the body ("Deadline N is at ..."). A message is marked
(POST /messages/ID/read) when its deadline is not pending (fired, ended
or missing from GET /deadlines). A message with a pending deadline, or
one whose body has no deadline id, stays unread. At most 100 per run.
--dry-run prints counts only and writes nothing. Socket: HUB_SOCKET,
token: client_env.
"""
import os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import client_env  # noqa: E402
from close_duplicate_cases import call  # noqa: E402

LIMIT = 100
_ID = re.compile(r"Deadline (\S+) is at ")


def eligible(messages, deadlines):
    """Return (ids to mark, count left pending) for unread messages."""
    state = {d["id"]: d.get("state") for d in deadlines}
    ids, pending = [], 0
    for m in messages:
        if m.get("type") != "deadline-late":
            continue
        found = _ID.match(m.get("body", ""))
        if not found:
            continue
        if state.get(found.group(1)) == "pending":
            pending += 1
        else:
            ids.append(m["id"])
    return ids, pending


def main(argv):
    dry = "--dry-run" in argv
    if [a for a in argv if a != "--dry-run"]:
        print("usage: mark-hub-late-read [--dry-run]", file=sys.stderr)
        return 2
    try:
        sock, tok = client_env.socket_path(), client_env.token()
        msgs = call(sock, "GET", "/messages?to=user&unread=1", tok)["messages"]
        dls = call(sock, "GET", "/deadlines", tok)["deadlines"]
        ids, pending = eligible(msgs, dls)
        batch = ids[:LIMIT]
        if not dry:
            for mid in batch:
                call(sock, "POST", "/messages/%s/read" % mid, tok, {})
        print("%s %d, still pending %d, left over %d" % (
            "would mark" if dry else "marked", len(batch), pending, len(ids) - len(batch)))
    except (OSError, client_env.ClientEnvError) as e:
        print("mark-hub-late-read: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
