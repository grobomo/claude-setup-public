#!/usr/bin/env python3
"""import_board.py: one-time import of a board export into hub tasks (#1797, Phase 5 day one).
Run: python3 -I import_board.py --socket HUB_SOCKET --export FILE.json
Reads a JSON export ({"cards": [...]}); no gh call. Each card becomes one hub task, found again
by payload.board_card, so a second run changes nothing. Prints a compare report (one line per
difference, then a summary line). Exit 0 = zero differences, 1 = differences or error.
Mapping: open -> ready, closed -> done (claim, then complete). Priority, deadline and links go
in the task payload. Every created task gets hold "imported" (contract v5, #1943); a task that
already exists is skipped, so a hold cleared since is not set again. Hub contract: modules/hub/contract/hub-api.json (POST /tasks, GET /tasks)."""
import argparse
import http.client
import json
import socket
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "hub"))
import client_env  # noqa: E402  the account token, read per call (#2686)

STATE_MAP = {"open": "ready", "closed": "done"}
FIELDS = ("priority", "deadline", "links")
HOLD = "imported"


class HubError(Exception):
    pass


def call(sock, method, path, body=None, token=None):
    class C(http.client.HTTPConnection):
        def connect(c):
            c.sock = socket.socket(socket.AF_UNIX)
            c.sock.settimeout(10)
            c.sock.connect(sock)
    c = C("localhost")
    try:
        tok = token or client_env.token()
        c.request(method, path, body=None if body is None else json.dumps(body),
                  headers={"X-Agent-Token": tok, "Content-Type": "application/json"})
        r = c.getresponse()
        raw = r.read()
    except (OSError, client_env.ClientEnvError) as e:
        raise HubError("%s %s: %s" % (method, path, e))
    finally:
        c.close()
    try:
        out = json.loads(raw) if raw else None
    except ValueError:
        out = None
    if r.status >= 300 or not isinstance(out, dict):
        raise HubError("%s %s: HTTP %s %s" % (method, path, r.status, raw[:200]))
    return out


def load(path):
    with open(path) as f:
        cards = json.load(f)["cards"]
    seen = set()
    for c in cards:
        if c["state"] not in STATE_MAP:
            raise HubError("card %s: unknown state %r" % (c["number"], c["state"]))
        if c["number"] in seen:
            raise HubError("card %s twice in export" % c["number"])
        seen.add(c["number"])
    return cards


def want(card):
    payload = {"board_card": card["number"]}
    for k in FIELDS:
        payload[k] = card.get(k)
    return {"title": card["title"], "payload": payload, "hold": HOLD}, STATE_MAP[card["state"]]


def existing(sock):
    out = {}
    for t in call(sock, "GET", "/tasks")["tasks"]:
        n = (t.get("payload") or {}).get("board_card")
        if n is not None:
            out[n] = t
    return out


def import_cards(sock, cards):
    have = existing(sock)
    created = 0
    for card in cards:
        if card["number"] in have:
            continue
        body, state = want(card)
        t = call(sock, "POST", "/tasks", body)
        if state == "done":
            lease = call(sock, "POST", "/tasks/%s/claim" % t["id"], {"ttl": 60})
            call(sock, "POST", "/leases/%s/complete" % lease["id"], {"result": {"imported": True}})
        created += 1
    return created


def compare(sock, cards):
    have = existing(sock)
    diffs = []
    for card in cards:
        n = card["number"]
        t = have.get(n)
        if t is None:
            diffs.append("#%s: missing in hub" % n)
            continue
        body, state = want(card)
        if t["title"] != body["title"]:
            diffs.append("#%s: title %r != %r" % (n, t["title"], body["title"]))
        if t["state"] != state:
            diffs.append("#%s: state %s != %s" % (n, t["state"], state))
        for k in FIELDS:
            if t["payload"].get(k) != body["payload"][k]:
                diffs.append("#%s: %s %r != %r" % (n, k, t["payload"].get(k), body["payload"][k]))
    return diffs


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--socket", required=True)
    ap.add_argument("--export", required=True)
    a = ap.parse_args(argv)
    try:
        cards = load(a.export)
        created = import_cards(a.socket, cards)
        diffs = compare(a.socket, cards)
    except (HubError, OSError, KeyError, ValueError) as e:
        print("import_board: %s" % e, file=sys.stderr)
        return 1
    for d in diffs:
        print("DIFF " + d)
    print("imported=%d cards=%d differences=%d" % (created, len(cards), len(diffs)))
    return 1 if diffs else 0


if __name__ == "__main__":
    sys.exit(main())
