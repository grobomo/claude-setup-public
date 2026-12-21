#!/usr/bin/env python3
"""Old model of RCA 0014: the Now column had four writers and none checked the
others; each wrote its own card, so the last write won and nobody was refused."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
import oldmodel  # noqa: E402

tasks = {}


def handle(method, path, query, body, agent, state):
    parts = path.strip("/").split("/")
    if path == "/health":
        return 200, {"ok": True}
    if method == "POST" and path == "/tasks":
        t = {"id": oldmodel.new_id(state, "t"), "title": body["title"], "state": "ready", "created_at": 0}
        tasks[t["id"]] = t
        return 201, t
    if method == "POST" and len(parts) == 3 and parts[2] == "claim":
        t = tasks[parts[1]]
        lid = oldmodel.new_id(state, "l")
        t.update(state="claimed", lease_id=lid)  # no check: the last writer wins
        state["events"].append({"type": "task.claimed", "agent": agent})
        return 201, {"id": lid, "task_id": t["id"], "agent": agent, "expires_at": 0}
    if method == "GET" and len(parts) == 2 and parts[0] == "tasks":
        return 200, tasks[parts[1]]
    if path == "/events":
        return 200, {"events": state["events"]}
    return 404, {"error": "not_found"}


oldmodel.serve(handle)
