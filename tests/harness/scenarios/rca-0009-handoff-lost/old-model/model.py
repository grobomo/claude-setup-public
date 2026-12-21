#!/usr/bin/env python3
"""Old model of RCA 0009: the handoff was a file shown once and then archived
(renamed handoff.md.done-*) by the SessionStart hook, which also fires on a
compaction; and it lived outside any store that survives a crash."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
import oldmodel  # noqa: E402

tasks, journal = {}, []


def handle(method, path, query, body, agent, state):
    if path == "/health":
        return 200, {"ok": True}
    if method == "POST" and path == "/tasks":
        t = {"id": oldmodel.new_id(state, "t"), "title": body["title"], "state": "ready", "created_at": 0}
        tasks[t["id"]] = t
        return 201, t
    if method == "POST" and path == "/journal":
        e = dict(body, id=oldmodel.new_id(state, "j"), agent=agent, at=0)
        journal.append(e)
        return 201, e
    if method == "GET" and path == "/journal":
        out = [e for e in journal if e["task"] == query.get("task")]
        for e in out:
            if e["type"] == "handoff":
                journal.remove(e)  # shown once, then archived
        return 200, {"entries": out}
    return 404, {"error": "not_found"}


oldmodel.serve(handle)
