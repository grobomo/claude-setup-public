"""Idempotent outbox for GitHub writes (rebuild Phase 4-12, #1770).

Every write a run asks for goes through send(). A write is named by a key,
task id plus step name (RCA 0003: a retry must not post twice). One small
JSON file per key under the outbox dir holds {key, text, state}:

  intent -> (post) -> sent

Crash rule: the intent is written (fsync, atomic rename) BEFORE the post,
and marked sent AFTER. A retry that finds an unsent intent asks GitHub
whether the text is already there (lookup) and posts only if it is not.
So a kill at any point posts at most once. If the lookup itself fails,
send() raises and does not post: unknown means do not post (at most once
beats at least once for a reply).

Phase 4 targets only the fake gh. The outbox moves into the hub in Phase 5
(decision 0152). Nothing here reads settings or touches live state.
"""
import json
import os
import re
import subprocess

INTENT, SENT = "intent", "sent"


class OutboxError(Exception):
    pass


def make_key(task_id, step):
    for part in (task_id, step):
        if not part or not re.fullmatch(r"[A-Za-z0-9._-]+", str(part)):
            raise OutboxError("bad key part: %r" % (part,))
    return "%s__%s" % (task_id, step)


def _path(outbox_dir, key):
    return os.path.join(outbox_dir, key + ".json")


def _load(path):
    try:
        with open(path) as f:
            return json.load(f)
    except FileNotFoundError:
        return None


def _save(path, rec):
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(rec, f)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def send(outbox_dir, task_id, step, text, post, lookup):
    """Post text once for (task_id, step). Returns "posted", "found" or "already".

    post(body) does the write; lookup(body) -> bool says if GitHub has it.
    The body is the text plus a hidden marker with the key, so lookup matches
    this step's own post and not the same words posted for another task.
    """
    key = make_key(task_id, step)
    os.makedirs(outbox_dir, exist_ok=True)
    path = _path(outbox_dir, key)
    rec = _load(path)
    if rec is None:
        rec = {"key": key, "text": text, "state": INTENT}
        _save(path, rec)  # intent first
    elif rec["text"] != text:
        raise OutboxError("key %s already holds other text" % key)
    if rec["state"] == SENT:
        return "already"
    body = "%s\n\n<!-- outbox:%s -->" % (text, key)
    if lookup(body):  # a retry after a kill between post and mark lands here
        result = "found"
    else:
        post(body)
        result = "posted"
    rec["state"] = SENT
    _save(path, rec)
    return result


def state(outbox_dir, task_id, step):
    rec = _load(_path(outbox_dir, make_key(task_id, step)))
    return rec["state"] if rec else None


def gh_target(repo, number, gh="gh"):
    """(post, lookup) for an issue comment through the gh CLI (argv list, no shell)."""
    def tagged(body):
        # #5102: one account posts all; an untagged body reads as the user
        if re.match(r"\[(claude|router|L2|L[1-4] [a-z][a-z0-9-]*)\]", body):
            return body
        return "[L4 outbox] " + body

    def post(body):
        body = tagged(body)
        subprocess.run([gh, "issue", "comment", str(number), "--repo", repo, "--body", body],
                       check=True, capture_output=True, text=True)

    def lookup(body):
        r = subprocess.run([gh, "issue", "view", str(number), "--repo", repo, "--json", "comments"],
                           check=True, capture_output=True, text=True)
        return any(c.get("body") == tagged(body) for c in json.loads(r.stdout).get("comments", []))

    return post, lookup
