#!/usr/bin/env python3
"""deadline_push: manager deadlines and the two phone alerts (#1730, decision 0150).

Three events only (decision 0150, amended by 0180):
  due   the deadline time has arrived and the task is not done;
  early the task was marked done before the deadline time;
  approval a card moved into Pending approval (one push per entry).
Nothing else (pain signals, other moves, ...) ever reaches this file.

State under STATE_DIR:
  deadlines.json       {"next": N, "items": [{id, when, text, card, done, event}]}
  deadline-events.jsonl one line per event: {seq, ts, id, kind, text}
  approval-cards.json  card numbers now in Pending approval (to spot new entries)
  deadline-seen        last event seq the user has seen (opening the app)
  push-subs.json       browser push subscriptions (from the app)
  vapid-private.pem    VAPID key (a secret the user approves; never made here)
No key file: events are still recorded (the in-app badge works), no push is sent.

CLI (also via tools/deadline):
  add WHEN "TEXT" [--card N]   WHEN: "YYYY-MM-DD HH:MM" (local), or +30m / +2h / +1d
  done ID | list | tick
Web Push is own code on python3-cryptography (RFC 8291 aes128gcm, RFC 8292 VAPID).
"""
import base64, json, os, struct, subprocess, sys, time, urllib.error, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "tools"))
from atomic_write import write_atomic  # noqa: E402

KINDS = {"due": "Deadline arrived", "early": "Ready early", "approval": "Needs approval"}
BOARD = os.path.join(HERE, "..", "..", "tools", "board")


def state_dir():
    return os.environ.get("STATE_DIR", os.path.expanduser("~/.local/state/claude-setup"))


def _p(name):
    return os.path.join(state_dir(), name)


def _load(name, default):
    try:
        with open(_p(name)) as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def _save(name, data):
    os.makedirs(state_dir(), exist_ok=True)
    write_atomic(_p(name), json.dumps(data))


def parse_when(s, now=None):
    now = time.time() if now is None else now
    s = s.strip()
    if s.startswith("+") and s[-1:] in "mhd" and s[1:-1].isdigit():
        return now + int(s[1:-1]) * {"m": 60, "h": 3600, "d": 86400}[s[-1]]
    for fmt in ("%Y-%m-%d %H:%M", "%Y-%m-%dT%H:%M"):
        try:
            return time.mktime(time.strptime(s, fmt))
        except ValueError:
            pass
    raise ValueError("bad WHEN: use 'YYYY-MM-DD HH:MM' or +30m / +2h / +1d")


def add(when, text, card=None, now=None):
    d = _load("deadlines.json", {"next": 1, "items": []})
    item = {"id": d["next"], "when": parse_when(when, now), "text": text[:200],
            "card": card, "done": None, "event": None}
    d["next"] += 1
    d["items"].append(item)
    _save("deadlines.json", d)
    return item


def done(i, now=None):
    d = _load("deadlines.json", {"next": 1, "items": []})
    for it in d["items"]:
        if it["id"] == i:
            if it["done"] is None:
                it["done"] = time.time() if now is None else now
                _save("deadlines.json", d)
            return it
    raise KeyError(i)


def _events():
    out = []
    try:
        with open(_p("deadline-events.jsonl")) as f:
            for ln in f:
                try:
                    out.append(json.loads(ln))
                except ValueError:
                    pass
    except OSError:
        pass
    return out


def badge_count():
    """Unseen deadline events plus unseen approvals still waiting (0180)."""
    seen = _load("deadline-seen", 0)
    waiting = set(_load("approval-cards.json", []))
    return sum(1 for e in _events() if e["seq"] > seen
               and (e["kind"] != "approval" or e.get("card") in waiting))


def mark_seen():
    ev = _events()
    _save("deadline-seen", max([e["seq"] for e in ev] or [0]))
    return 0


def subscribe(sub):
    """Keep one subscription per endpoint; only https endpoints with keys."""
    ep = sub.get("endpoint") if isinstance(sub, dict) else None
    k = sub.get("keys") if isinstance(sub, dict) else None
    ok = (isinstance(ep, str) and ep.startswith(("https://", "http://127.0.0.1"))
          and len(ep) < 1000 and isinstance(k, dict)
          and isinstance(k.get("p256dh"), str) and isinstance(k.get("auth"), str))
    if not ok:
        return False
    subs = [s for s in _load("push-subs.json", []) if s.get("endpoint") != ep]
    subs.append({"endpoint": ep, "keys": {"p256dh": k["p256dh"], "auth": k["auth"]}})
    _save("push-subs.json", subs[-20:])
    return True


# ---- Web Push (own code on python3-cryptography) ----

def b64u(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def unb64u(s):
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def encrypt(payload, p256dh, auth, as_priv=None, salt=None):
    """RFC 8291 aes128gcm body for one subscription (keys as base64url)."""
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    from cryptography.hazmat.primitives.kdf.hkdf import HKDF
    ua_pub = unb64u(p256dh)
    as_priv = as_priv or ec.generate_private_key(ec.SECP256R1())
    as_pub = as_priv.public_key().public_bytes(
        serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)
    shared = as_priv.exchange(ec.ECDH(), ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), ua_pub))
    ikm = HKDF(hashes.SHA256(), 32, unb64u(auth), b"WebPush: info\0" + ua_pub + as_pub).derive(shared)
    salt = salt or os.urandom(16)
    cek = HKDF(hashes.SHA256(), 16, salt, b"Content-Encoding: aes128gcm\0").derive(ikm)
    nonce = HKDF(hashes.SHA256(), 12, salt, b"Content-Encoding: nonce\0").derive(ikm)
    ct = AESGCM(cek).encrypt(nonce, payload + b"\x02", None)  # 0x02 = last record
    return salt + struct.pack(">IB", 4096, len(as_pub)) + as_pub + ct


def vapid_headers(endpoint, pem, now=None):
    """RFC 8292: Authorization header value from the PEM private key."""
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature
    key = serialization.load_pem_private_key(pem, None)
    u = urllib.parse.urlparse(endpoint)
    claims = {"aud": "%s://%s" % (u.scheme, u.netloc), "exp": int((now or time.time()) + 12 * 3600),
              "sub": os.environ.get("VAPID_SUB", "mailto:admin@invalid.example")}
    seg = lambda o: b64u(json.dumps(o, separators=(",", ":")).encode())  # noqa: E731
    msg = (seg({"typ": "JWT", "alg": "ES256"}) + "." + seg(claims)).encode()
    r, s = decode_dss_signature(key.sign(msg, ec.ECDSA(hashes.SHA256())))
    pub = key.public_key().public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)
    return "vapid t=%s.%s,k=%s" % (msg.decode(), b64u(r.to_bytes(32, "big") + s.to_bytes(32, "big")), b64u(pub))


def public_key_b64u():
    """The app key the browser subscribes with; None until the user's key exists."""
    try:
        with open(_p("vapid-private.pem"), "rb") as f:
            pem = f.read()
        from cryptography.hazmat.primitives import serialization
        k = serialization.load_pem_private_key(pem, None)
        return b64u(k.public_key().public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint))
    except (OSError, ValueError, ImportError):
        return None


def send_push(sub, payload, pem):
    """POST one encrypted message. Returns the HTTP status (0 = network error)."""
    body = encrypt(payload, sub["keys"]["p256dh"], sub["keys"]["auth"])
    req = urllib.request.Request(sub["endpoint"], body, method="POST", headers={
        "Content-Encoding": "aes128gcm", "Content-Type": "application/octet-stream",
        "TTL": "86400", "Urgency": "high", "Authorization": vapid_headers(sub["endpoint"], pem)})
    try:
        with urllib.request.urlopen(req, timeout=15) as r:
            return r.status
    except urllib.error.HTTPError as e:
        return e.code
    except OSError:
        return 0


COPY_MAX_AGE = 180  # seconds: a saved cards list younger than this is trusted (#3599)


def cards_copy_path():
    return os.environ.get("DEADLINE_CARDS_COPY") or _p("cards-json-cache.json")


def _copy_rows():
    """The router's saved cards list if it is fresh and a JSON list, else None."""
    try:
        path = cards_copy_path()
        if not 0 <= time.time() - os.path.getmtime(path) < COPY_MAX_AGE:
            return None
        with open(path) as f:
            rows = json.load(f)
        return rows if isinstance(rows, list) else None
    except (OSError, ValueError):
        return None


def _board_rows():
    """Cards read from the board; None if it cannot be read."""
    try:
        r = subprocess.run([sys.executable, "-I", BOARD, "cards-json"], capture_output=True, text=True, timeout=60)
        rows = json.loads(r.stdout)
        return None if r.returncode else rows
    except (OSError, ValueError, TypeError, subprocess.SubprocessError):
        return None


def pending_cards():
    """Card numbers whose board status is Pending approval; None if no cards can be read.
    A fresh saved copy of the cards list is read first; the board only when it is stale."""
    rows = _copy_rows()
    if rows is None:
        rows = _board_rows()
    try:
        return None if rows is None else {c["number"] for c in rows if c.get("status") == "Pending approval" and c.get("number")}
    except (TypeError, KeyError, AttributeError):
        return None


def tick(now=None, sender=send_push, approvals=None):
    """Record new events and push each one. Returns the list of new events.
    approvals() gives the cards now in Pending approval (or None: skip)."""
    now = time.time() if now is None else now
    d = _load("deadlines.json", {"next": 1, "items": []})
    ev = _events()
    seq = max([e["seq"] for e in ev] or [0])
    new = []
    for it in d["items"]:
        if it["event"]:
            continue
        if it["done"] is not None and it["done"] < it["when"]:
            kind = "early"
        elif it["when"] <= now:
            kind = "due"
        else:
            continue
        seq += 1
        it["event"] = kind
        new.append({"seq": seq, "ts": now, "id": it["id"], "kind": kind, "text": it["text"], "card": it["card"]})
    cur = (approvals or pending_cards)()
    if cur is not None:
        known = set(_load("approval-cards.json", []))
        first = not os.path.exists(_p("approval-cards.json"))
        for n in sorted(cur - known):
            if first:  # first run: the cards already waiting are no event
                break
            seq += 1
            new.append({"seq": seq, "ts": now, "id": None, "kind": "approval", "text": "Card #%s needs approval" % n, "card": n})
        _save("approval-cards.json", sorted(cur))
    if not new:
        return []
    os.makedirs(state_dir(), exist_ok=True)
    with open(_p("deadline-events.jsonl"), "a") as f:  # events first: a crash then repeats no push
        for e in new:
            f.write(json.dumps(e) + "\n")
    _save("deadlines.json", d)
    try:
        with open(_p("vapid-private.pem"), "rb") as f:
            pem = f.read()
    except OSError:
        print("deadline: no vapid-private.pem; %d event(s) recorded, no push sent" % len(new), file=sys.stderr)
        return new
    subs = _load("push-subs.json", [])
    dead = set()
    count = badge_count()
    for e in new:
        msg = json.dumps({"title": KINDS[e["kind"]], "body": e["text"], "count": count, "card": e["card"]}).encode()
        for s in subs:
            if sender(s, msg, pem) in (404, 410):
                dead.add(s["endpoint"])
    if dead:
        _save("push-subs.json", [s for s in subs if s["endpoint"] not in dead])
    return new


def main(argv):
    if not argv:
        print(__doc__.split("CLI", 1)[1].strip(), file=sys.stderr)
        return 2
    cmd, a = argv[0], argv[1:]
    try:
        if cmd == "add" and len(a) in (2, 4) and (len(a) == 2 or a[2] == "--card"):
            it = add(a[0], a[1], int(a[3]) if len(a) == 4 else None)
            print("added %d: %s at %s" % (it["id"], it["text"], time.strftime("%Y-%m-%d %H:%M", time.localtime(it["when"]))))
        elif cmd == "done" and len(a) == 1:
            done(int(a[0]))
            print("done %s" % a[0])
        elif cmd == "list":
            for it in _load("deadlines.json", {"items": []})["items"]:
                print("%d  %s  %s  %s%s" % (it["id"], time.strftime("%Y-%m-%d %H:%M", time.localtime(it["when"])),
                      "done" if it["done"] else "open", it["text"], "  #%s" % it["card"] if it["card"] else ""))
        elif cmd == "tick" and not a:
            for e in tick():
                print("event %s: %s" % (e["kind"], e["text"]))
        else:
            print("usage: deadline add WHEN \"TEXT\" [--card N] | done ID | list | tick", file=sys.stderr)
            return 2
    except (ValueError, KeyError) as e:
        print("deadline: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
