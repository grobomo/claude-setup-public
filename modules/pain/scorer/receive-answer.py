#!/usr/bin/python3 -I
"""Take one signed spot-check answer into the chain (#3225, plan C3, part of #1728).

usage: receive-answer.py CHAIN SPOTCHECK KEYFILE < MESSAGE
MESSAGE: one JSON object {"week","card","answer","nonce","sig"}.
sig = hex HMAC-SHA256, key = the bytes of KEYFILE (stripped), over the
JSON of the other four fields (sort_keys, separators , and :).
Checks, in order: signature; answer is "ok" or "problem"; week equals
the week in SPOTCHECK (spotcheck.json, #3211) so an old week is
refused; card is in that week's list; nonce not already in the chain.
Then appends {"kind":"spot-answer","week","card","answer","nonce",
"received_at"} through pain_chain, under a lock on CHAIN.lock held
from the nonce check to the append.
Exit 0 appended. Exit 1 refused (nothing written). Exit 2 usage or an
unreadable SPOTCHECK, KEYFILE or CHAIN. The refusal reason goes to stderr.
"""
import fcntl, hashlib, hmac, json, os, sys, time

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
import pain_chain  # noqa: E402

FIELDS = ("week", "card", "answer", "nonce")


def sign(key, msg):
    body = json.dumps({k: msg[k] for k in FIELDS}, sort_keys=True,
                      separators=(",", ":")).encode()
    return hmac.new(key, body, hashlib.sha256).hexdigest()


def refuse(why):
    print("receive-answer: refused: " + why, file=sys.stderr)
    return 1


def main(argv):
    if len(argv) != 4 or argv[1] in ("-h", "--help"):
        print(__doc__.strip())
        return 2
    chain, spot, keyfile = argv[1:]
    try:
        with open(keyfile, "rb") as f:
            key = f.read().strip()
        with open(spot, encoding="utf-8") as f:
            week = json.load(f)
        cards = week["cards"]
        wk = week["week"]
    except (OSError, ValueError, KeyError, TypeError):
        print("receive-answer: cannot read keyfile or spotcheck",
              file=sys.stderr)
        return 2
    if not key:
        print("receive-answer: empty key", file=sys.stderr)
        return 2
    try:
        msg = json.loads(sys.stdin.buffer.read().decode("utf-8"))
        ok = isinstance(msg, dict) and set(msg) == set(FIELDS) | {"sig"}
    except ValueError:
        ok = False
    if not ok:
        return refuse("not a message with the five fields")
    sig = msg["sig"]
    if (not isinstance(sig, str) or not isinstance(msg["nonce"], str)
            or not 0 < len(msg["nonce"]) <= 64):
        return refuse("bad sig or nonce")
    try:
        good = hmac.compare_digest(sig, sign(key, msg))
    except TypeError:
        good = False
    if not good:
        return refuse("bad signature")
    if msg["answer"] not in ("ok", "problem"):
        return refuse("answer is not ok or problem")
    if msg["week"] != wk:
        return refuse("not the current week")
    c = msg["card"]
    if isinstance(c, bool) or not isinstance(c, int) or c not in cards:
        return refuse("card not in the week list")
    if os.path.exists(chain) and not os.path.isfile(chain):
        print("receive-answer: not a file: " + chain, file=sys.stderr)
        return 2
    try:
        lockfd = os.open(chain + ".lock",
                         os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    except OSError:
        print("receive-answer: lock file unusable", file=sys.stderr)
        return 2
    try:
        fcntl.flock(lockfd, fcntl.LOCK_EX)
        if os.path.exists(chain) and not pain_chain.verify(chain)[0]:
            return refuse("chain is broken")
        for line in pain_chain._lines(chain):
            d = json.loads(line).get("data")
            if isinstance(d, dict) and d.get("kind") == "spot-answer" \
                    and d.get("nonce") == msg["nonce"]:
                return refuse("nonce already used")
        data = {"kind": "spot-answer", "week": wk, "card": c,
                "answer": msg["answer"], "nonce": msg["nonce"],
                "received_at": time.strftime("%Y-%m-%dT%H:%M:%SZ",
                                             time.gmtime())}
        pain_chain.append(chain, data)
    finally:
        os.close(lockfd)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
