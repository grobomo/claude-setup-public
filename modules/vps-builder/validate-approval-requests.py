#!/usr/bin/python3 -I
"""Validate the queued deploy requests (#453, plan #450 phase 4).

Called by .github/workflows/apply-pending-approvals.yml in a job that
has NO environment, so a bad request fails before any approval is
asked. Reads a JSON file (arg 1): a list of up to 5 requests.

  {"kind": "deploy-fleet", "tags": "claude_ro", "limit": "h1,h2",
   "apply": false, "card": 123}
  {"kind": "sign-log-cert", "name": "host-a", "csr_b64": "..."}

Same allow-lists as run-fleet-deploy.sh and sign-log-cert.sh (the
real scripts check again inside the gated job). Unknown kinds and
unknown keys are refused. Prints two lines for $GITHUB_OUTPUT:
  deploy=<json list>   sign=<json list>
Exit: 0 ok, 2 bad input.
"""
import json
import re
import sys

MAX_REQUESTS = 5
MAX_CSR = 8000
TAGS = re.compile(r"[a-z_]+(,[a-z_]+)*")
LIMIT = re.compile(r"[A-Za-z0-9_.-]+(,[A-Za-z0-9_.-]+)*")
NAME = re.compile(r"[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?")
B64 = re.compile(r"[A-Za-z0-9+/=]+")


def die(msg):
    print("validate-approval-requests: " + msg, file=sys.stderr)
    sys.exit(2)


def text(req, key, pattern, i, required=True):
    v = req.get(key, "" if not required else None)
    if not isinstance(v, str):
        die("request %d: %s must be a string" % (i, key))
    if v == "" and not required:
        return v
    if not pattern.fullmatch(v):
        die("request %d: %s has characters not allowed" % (i, key))
    return v


def check(req, i):
    if not isinstance(req, dict):
        die("request %d: must be an object" % i)
    kind = req.get("kind")
    if kind == "deploy-fleet":
        allowed = {"kind", "tags", "limit", "apply", "card"}
    elif kind == "sign-log-cert":
        allowed = {"kind", "name", "csr_b64", "card"}
    else:
        die("request %d: kind must be deploy-fleet or sign-log-cert" % i)
    extra = set(req) - allowed
    if extra:
        die("request %d: unknown key(s): %s" % (i, ", ".join(sorted(extra))))
    # "card": N names the board card the request belongs to; read by
    # tools/approval-queue, never passed on to the gated job.
    card = req.get("card", 1)
    if type(card) is not int or card < 1:
        die("request %d: card must be a positive whole number" % i)
    if kind == "deploy-fleet":
        apply = req.get("apply", False)
        if not isinstance(apply, bool):
            die("request %d: apply must be true or false" % i)
        return kind, {
            "tags": text(req, "tags", TAGS, i),
            "limit": text(req, "limit", LIMIT, i, required=False),
            "apply": apply,
        }
    csr = text(req, "csr_b64", B64, i)
    if len(csr) > MAX_CSR:
        die("request %d: csr_b64 longer than %d" % (i, MAX_CSR))
    return kind, {"name": text(req, "name", NAME, i), "csr_b64": csr}


def main(argv):
    if len(argv) != 2:
        die("usage: validate-approval-requests.py FILE.json")
    try:
        with open(argv[1], encoding="utf-8") as f:
            reqs = json.load(f)
    except (OSError, ValueError) as e:
        die("cannot read %s: %s" % (argv[1], e))
    if not isinstance(reqs, list):
        die("the file must hold a JSON list")
    if len(reqs) > MAX_REQUESTS:
        die("more than %d requests" % MAX_REQUESTS)
    out = {"deploy-fleet": [], "sign-log-cert": []}
    for i, req in enumerate(reqs, 1):
        kind, clean = check(req, i)
        out[kind].append(clean)
    # Compact JSON, one line: safe for $GITHUB_OUTPUT.
    print("deploy=" + json.dumps(out["deploy-fleet"], separators=(",", ":")))
    print("sign=" + json.dumps(out["sign-log-cert"], separators=(",", ":")))


main(sys.argv)
