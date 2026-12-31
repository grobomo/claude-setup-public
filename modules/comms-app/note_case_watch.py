#!/usr/bin/env python3
"""note_case_watch.py (#3960, part of #1728): sticky note case watch.

A note linked to a case (notes_chain.link_case) is watched: the first
answering comment on that case, posted after the note was added, is
written as the note's answer (notes_chain.answer) and posted once in
the chat. A note with case=0 is not watched. An answered note is not
watched again, so a second pass posts nothing (the once-guard).

Callers inject list_comments(case) -> [{"body", "at", "author"}] and
post(nid, text, case); wiring into the app is a later card.
Both kinds (#4286): questions link their case via link_case, requests
via the card the secretary filed (notes_chain.requests). overdue() lists
each item open past MAX_AGE once, for the sticky-note-pain path.
"""
import notes_chain as nc

# Machine posts on a case (router, workers, bots) are not answers.
MACHINE_PREFIXES = ("[L", "<!--")


def answers(comment, note):
    """True when comment answers note: human text, newer than the note."""
    body = (comment.get("body") or "").strip()
    if not body or body.startswith(MACHINE_PREFIXES):
        return False
    if str(comment.get("author", "")).endswith("[bot]"):
        return False
    return float(comment.get("at") or 0) >= float(note.get("at") or 0)


def watch_once(state, list_comments, post):
    """One pass over the notes; returns the ids answered this pass."""
    done = []
    for n in nc.notes(state):
        if n["status"] != "open":
            continue  # once-guard: answered notes are never posted again
        case = int(n.get("case") or 0)
        if not case:
            continue  # unlinked: waits until a case is linked
        for c in list_comments(case):
            if answers(c, n):
                nc.answer(state, n["id"], c["body"], case)
                post(n["id"], nc.screen(c["body"], nc.ANSWER_MAX), case)
                done.append(n["id"])
                break
    return done


MAX_AGE = 3600


def subject(item):
    """Pain subject; ids of the two kinds overlap, so the kind is in it."""
    return ("request-%d" if item.get("kind") == "request" else "note-%d") % item["id"]


def overdue(items, now):
    """(subject, minutes) once per item open past MAX_AGE."""
    out = {}
    for n in items:
        if n["status"] == "open" and now - float(n.get("at") or 0) > MAX_AGE:
            out.setdefault(subject(n), int((now - n["at"]) // 60))
    return sorted(out.items())


def raise_overdue(items, now, pain):
    """Call pain(subject, evidence) exactly once per overdue item."""
    for subj, mins in overdue(items, now):
        pain(subj, "%s open %d min, no answer" % (subj, mins))
