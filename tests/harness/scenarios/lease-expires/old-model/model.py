#!/usr/bin/env python3
"""Old model of lease-expires (#2122): a stale claim was freed only by a
sweep at a tick (POST /_expire), not on every call (plan rebuild-phase-1,
exit test 4). A route call after the expiry time still sees it claimed."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
import oldmodel  # noqa: E402

LAZY = False  # True = the hub's lazy expiry (mutation check only)
tasks, leases = {}, {}


def now():
    try:
        with open(os.environ["HUB_CLOCK_FILE"]) as f:
            return int(f.read().strip())
    except (KeyError, OSError, ValueError):
        return 0


def sweep(state):
    for lid, ls in list(leases.items()):
        if ls["expires_at"] <= now():
            tasks[ls["task_id"]].update(state="ready", lease_id=None)
            state["events"].append({"type": "lease.expired", "lease": lid})
            del leases[lid]


def handle(method, path, query, body, agent, state):
    if LAZY:
        sweep(state)
    parts = path.strip("/").split("/")
    if path == "/health":
        return 200, {"ok": True}
    if method == "POST" and path == "/_expire":
        sweep(state)
        return 200, {"ok": True}
    if method == "POST" and path == "/tasks":
        t = {"id": oldmodel.new_id(state, "t"), "title": body["title"], "state": "ready", "created_at": now()}
        tasks[t["id"]] = t
        return 201, t
    if method == "POST" and len(parts) == 3 and parts[2] == "claim":
        t = tasks[parts[1]]
        if t["state"] != "ready":
            return 409, {"error": "conflict"}
        lid = oldmodel.new_id(state, "l")
        ls = {"id": lid, "task_id": t["id"], "agent": agent,
              "expires_at": now() + int((body or {}).get("ttl", 600))}
        leases[lid] = ls
        t.update(state="claimed", lease_id=lid)
        state["events"].append({"type": "task.claimed", "agent": agent})
        return 201, ls
    if method == "GET" and len(parts) == 2 and parts[0] == "tasks":
        return 200, tasks[parts[1]]
    if path == "/events":
        return 200, {"events": state["events"]}
    return 404, {"error": "not_found"}


oldmodel.serve(handle)
