"""Merger on hub verdicts (rebuild Phase 5-11, #1866, part of #1728).

tools/route-merge-green-prs asks this file two things when the `review`
switch is not `old`: what does the hub say about THIS head sha (hub_ok),
and how does that compare with what the sweep decided (shadow_row).
Read only: one GET /verdicts over the hub's unix socket, one appended
line in a local file. No GitHub call, no write to the hub.

The hub says approve/reject; the plan says ok/changes. approve is ok.
Fail closed: no socket, a hub error, no verdict, a verdict for another
sha, or a newest verdict of reject all give False (never "merge").
"""
import http.client
import importlib.util
import json
import os
import socket
import urllib.parse
import sys as _sys
_sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "hub"))
import client_env  # noqa: E402  the account token and socket (#2649)

_HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("ledger", os.path.join(_HERE, "ledger.py"))
ledger = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ledger)

PAIR = "merge"
SHADOW_FILE = "shadow-merge.jsonl"  # in the cutover state dir; journal-shaped lines


class _Conn(http.client.HTTPConnection):
    def __init__(self, sock):
        super().__init__("localhost", timeout=5)
        self._path = sock

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(5)
        self.sock.connect(self._path)


def newest_answer(verdicts, sha):
    """'ok' / 'changes' / None from a GET /verdicts list: only rows whose
    sha is exactly `sha` count; the newest (by at, later row wins a tie)."""
    best = None
    for v in verdicts or []:
        if not sha or v.get("sha") != sha or v.get("verdict") not in ("approve", "reject"):
            continue
        if best is None or v.get("at", 0) >= best.get("at", 0):
            best = v
    if best is None:
        return None
    return "ok" if best["verdict"] == "approve" else "changes"


def hub_answer(sha, sock=None):
    """The hub's answer for the head sha, or None (also when the hub is down)."""
    sock = sock or os.environ.get("HUB_SOCKET")
    if not sock or not sha:
        return None
    c = _Conn(sock)
    try:
        c.request("GET", "/verdicts?sha=" + urllib.parse.quote(sha, safe=""),
                  headers={"X-Agent-Token": client_env.token()})
        r = c.getresponse()
        if r.status != 200:
            return None
        return newest_answer(json.loads(r.read()).get("verdicts"), sha)
    except Exception:  # bad status line, truncated reply, anything: fail closed
        return None
    finally:
        c.close()


def hub_ok(sha, sock=None):
    return hub_answer(sha, sock) == "ok"


def shadow_row(pr, sha, sweep_merges, hub_says_ok, at):
    """Ledger row for one PR head, or None when neither side would merge.
    old = the sweep's gates passed; new = the hub said ok for this sha."""
    old = {"kind": "merge"} if sweep_merges else None
    new = None
    if hub_says_ok:  # hub ok where the gates refuse: the unsafe class
        new = {"kind": "merge", "unsafe": not sweep_merges}
    if old is None and new is None:
        return None
    return ledger.row(PAIR, "%s@%s" % (pr, sha), old, new, at)


def write_shadow(state_dir, r):
    """Append the row as a journal-shaped line (the outbox; never the hub)."""
    d = os.path.join(state_dir, "cutover")
    os.makedirs(d, mode=0o700, exist_ok=True)
    with open(os.path.join(d, SHADOW_FILE), "a") as f:
        f.write(json.dumps(ledger.to_journal(r), sort_keys=True) + "\n")
