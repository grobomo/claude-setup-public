#!/usr/bin/env python3
"""test_deadline_push.py: deadline alerts with a fake push subscription (#1730).

Logic tests use a recording sender (run anywhere). The crypto test posts to a
local fake push service and decrypts with its own RFC 8291 code; it skips
when python3-cryptography is missing. Then a real server run checks the
routes. Run: python3 -I test_deadline_push.py ; prints PASS/FAIL, "failed N".
"""
import atexit, http.server, json, os, shutil, socket, subprocess, sys, tempfile, threading, time
import urllib.request

H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
os.environ["STATE_DIR"] = st = os.path.join(d, "st")
os.makedirs(st)
import deadline_push as dp  # noqa: E402
real_pending = dp.pending_cards
dp.pending_cards = lambda: None  # no board here (#2256)

SUB = {"endpoint": "https://push.example/s1", "keys": {"p256dh": "x", "auth": "y"}}
sent = []
rec = lambda sub, msg, pem: sent.append(json.loads(msg)) or 201  # noqa: E731
open(os.path.join(st, "vapid-private.pem"), "wb").write(b"fake")
check("subscribe accepts a good subscription", dp.subscribe(SUB))
check("subscribe refuses a bad endpoint", not dp.subscribe({"endpoint": "ftp://x", "keys": SUB["keys"]}))
open(os.path.join(st, "pain-signals.jsonl"), "w").write('{"kind":"pain"}\n')

t0 = time.time()
a = dp.add("+2m", "ship the thing", 7, now=t0)
b = dp.add("+1d", "later task", None, now=t0)
check("before the deadline: no event, no push", dp.tick(t0 + 60, rec) == [] and sent == [])
dp.done(b["id"], now=t0 + 90)
ev = dp.tick(t0 + 100, rec)
check("done early: one 'early' push", [e["kind"] for e in ev] == ["early"] and len(sent) == 1)
check("push text is the task", sent[0]["body"] == "later task" and sent[0]["title"] == "Ready early")
ev = dp.tick(t0 + 121, rec)
check("due in 2 min: one 'due' push", [e["kind"] for e in ev] == ["due"] and len(sent) == 2)
check("badge counts the two events", sent[1]["count"] == 2 and dp.badge_count() == 2)
check("repeat tick sends nothing more", dp.tick(t0 + 500, rec) == [] and len(sent) == 2)
dp.mark_seen()
check("opening the app clears the badge", dp.badge_count() == 0)
n = len(sent)
dp.tick(t0 + 9999, rec)
check("a pain signal file alone sends none", len(sent) == n)
c = dp.add("+1m", "done late", None, now=t0)
dp.done(c["id"], now=t0 + 200)
check("done after the deadline is 'due', not 'early'", [e["kind"] for e in dp.tick(t0 + 300, rec)] == ["due"])
check("CLI: bad WHEN fails", dp.main(["add", "never", "x"]) == 1)
for bad in (["add", "+5m"], ["done", "99"], []):
    check("CLI refuses %r" % bad, dp.main(bad) != 0)

# gone subscription (410) is dropped
dp.add("+1m", "gone", None, now=t0)
dp.tick(t0 + 9999, lambda s, m, p: 410)
check("a 410 answer removes the subscription", dp._load("push-subs.json", None) == [])

# no key file: event recorded, nothing sent
os.remove(os.path.join(st, "vapid-private.pem"))
dp.add("+1m", "nokey", None, now=t0)
sent.clear()
ev = dp.tick(t0 + 9999, rec)
check("no key: event kept for the badge, no push", len(ev) == 1 and sent == [] and dp.badge_count() >= 1)

try:
    import cryptography  # noqa: F401
    have = True
except ImportError:
    have = False
    print("skip  crypto round trip: python3-cryptography not installed")


def fake_decrypt(body, ua_priv, auth):
    """RFC 8291 section 3 from the spec, independent of encrypt()."""
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    from cryptography.hazmat.primitives.kdf.hkdf import HKDF
    salt, idlen = body[:16], body[20]
    as_pub = body[21:21 + idlen]
    ct = body[21 + idlen:]
    ua_pub = ua_priv.public_key().public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)
    shared = ua_priv.exchange(ec.ECDH(), ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), as_pub))
    ikm = HKDF(hashes.SHA256(), 32, auth, b"WebPush: info\0" + ua_pub + as_pub).derive(shared)
    cek = HKDF(hashes.SHA256(), 16, salt, b"Content-Encoding: aes128gcm\0").derive(ikm)
    nonce = HKDF(hashes.SHA256(), 12, salt, b"Content-Encoding: nonce\0").derive(ikm)
    pt = AESGCM(cek).decrypt(nonce, ct, None)
    return pt[:pt.rindex(b"\x02")]


if have:
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    ua = ec.generate_private_key(ec.SECP256R1())
    ua_pub = ua.public_key().public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)
    auth = os.urandom(16)
    vk = ec.generate_private_key(ec.SECP256R1())
    pem = vk.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption())
    open(os.path.join(st, "vapid-private.pem"), "wb").write(pem)
    got = []

    class H1(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            got.append((dict(self.headers), self.rfile.read(int(self.headers["Content-Length"]))))
            self.send_response(201)
            self.end_headers()

        def log_message(self, *a):
            pass

    srv = http.server.HTTPServer(("127.0.0.1", 0), H1)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    open(os.path.join(st, "push-subs.json"), "w").write("[]")
    sub = {"endpoint": "http://127.0.0.1:%d/push" % srv.server_port,
           "keys": {"p256dh": dp.b64u(ua_pub), "auth": dp.b64u(auth)}}
    check("fake subscription accepted", dp.subscribe(sub))
    dp.add("+2m", "real push", 3, now=t0)
    dp.tick(t0 + 121)
    srv.shutdown()
    check("fake push service got exactly one POST", len(got) == 1)
    if got:
        hdr, body = got[0]
        msg = json.loads(fake_decrypt(body, ua, auth))
        check("payload decrypts to the alert", msg["title"] == "Deadline arrived" and msg["body"] == "real push")
        check("aes128gcm header", hdr.get("Content-Encoding") == "aes128gcm")
        a_ = hdr["Authorization"]
        t, k = a_[len("vapid t="):].split(",k=")
        check("vapid key matches the key file", dp.unb64u(k) == vk.public_key().public_bytes(
            serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint))
        from cryptography.hazmat.primitives import hashes
        from cryptography.hazmat.primitives.asymmetric.utils import encode_dss_signature
        h64, c64, s64 = t.split(".")
        sig = dp.unb64u(s64)
        try:
            vk.public_key().verify(encode_dss_signature(int.from_bytes(sig[:32], "big"), int.from_bytes(sig[32:], "big")),
                                   (h64 + "." + c64).encode(), ec.ECDSA(hashes.SHA256()))
            ok = True
        except Exception:
            ok = False
        check("vapid signature verifies", ok)
        check("vapid audience is the endpoint origin", json.loads(dp.unb64u(c64))["aud"] == "http://127.0.0.1:%d" % srv.server_port)

# ---- the real server routes ----
gh = os.path.join(d, "gh")
open(gh, "w").write("#!/bin/sh\necho '{}'\n")
os.chmod(gh, 0o755)
s = socket.socket()
s.bind(("127.0.0.1", 0))
port = s.getsockname()[1]
s.close()
env = dict(os.environ, GH=gh, STATE_DIR=st, COMMS_REPO="o/r", BIND="127.0.0.1", PORT=str(port),
           COMMS_PEOPLE="127.0.0.1=user1", COMMS_LIVE_DIR=os.path.join(d, "live"))
p = subprocess.Popen([sys.executable, "-I", os.path.join(H, "..", "serve-comms-app.py")], env=env,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
U = "http://127.0.0.1:%d" % port


def call(path, body=None):
    for _ in range(40):
        try:
            rq = urllib.request.Request(U + path, None if body is None else json.dumps(body).encode(),
                                        {"Content-Type": "application/json"})
            r = urllib.request.urlopen(rq, timeout=5)
            return r.status, r.read().decode()
        except urllib.error.HTTPError as e:
            return e.code, e.read().decode()
        except OSError:
            time.sleep(0.3)
    return 0, ""


try:
    c, b = call("/sw.js")
    check("/sw.js served, shows only a notification and badge", c == 200 and "showNotification" in b and "setAppBadge" in b)
    c, b = call("/push.js")
    check("/push.js asks permission only inside the click handler",
          c == 200 and b.index("requestPermission") > b.index('addEventListener("click"'))
    c, b = call("/")
    check("home page loads push.js and the button", 'src="push.js"' in b and 'id="pushon"' in b)
    import re
    tok = re.search(r'data-token="([^"]+)"', b).group(1)
    c, b = call("/api/push-state")
    check("push-state has count and key", c == 200 and set(json.loads(b)) == {"count", "key"})
    c, _ = call("/api/push-sub", {"token": tok, "sub": {"endpoint": "javascript:1"}})
    check("push-sub refuses a bad subscription", c == 400)
    c, _ = call("/api/push-sub", {"token": tok, "sub": SUB})
    check("push-sub stores a good one", c == 200 and any(x["endpoint"] == SUB["endpoint"] for x in dp._load("push-subs.json", [])))
    before = json.loads(call("/api/push-state")[1])["count"]
    c, _ = call("/api/push-seen", {"token": "wrong"})
    check("push-seen needs the page token", c == 403)
    c, b = call("/api/push-seen", {"token": tok})
    check("push-seen clears the count", before >= 1 and c == 200 and json.loads(call("/api/push-state")[1])["count"] == 0)
finally:
    p.terminate()
    p.wait(10)

# saved cards list (#3599)
dp.pending_cards = real_pending
calls = []
dp._board_rows = lambda: calls.append(1) or [{"number": 99, "status": "Pending approval"}]
cp = os.path.join(d, "cards.json")
os.environ["DEADLINE_CARDS_COPY"] = cp


def put(text, age):
    open(cp, "w").write(text)
    os.utime(cp, (time.time() - age,) * 2)


put(json.dumps([{"number": 7, "status": "Pending approval"}, {"number": 8, "status": "Done"}]), 60)
check("fresh copy: cards read from it, board not called", dp.pending_cards() == {7} and calls == [])
put(json.dumps([{"number": 7, "status": "Pending approval"}]), 400)
check("old copy: board read once and used", dp.pending_cards() == {99} and len(calls) == 1)
os.remove(cp)
check("missing copy: board read once", dp.pending_cards() == {99} and len(calls) == 2)
put('{"number": 7}', 10)
check("copy not a list: board read once", dp.pending_cards() == {99} and len(calls) == 3)
del os.environ["DEADLINE_CARDS_COPY"]
check("copy defaults to STATE_DIR/cards-json-cache.json", dp.cards_copy_path() == os.path.join(st, "cards-json-cache.json"))

print(f"failed {fails}")
sys.exit(1 if fails else 0)
