#!/usr/bin/env python3
"""Tests for the deadman webpush: backend (#2067, decision 0171).

A fake local push service records each POST; the body is decrypted with
separate RFC 8291 code (lesson 1730), not with deadline_push.encrypt().
Skips the crypto checks with a printed line if python3-cryptography is missing.
"""
import json, os, shutil, subprocess, sys, tempfile, threading, unittest
from http.server import BaseHTTPRequestHandler, HTTPServer

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "deadman"))
import channels  # noqa: E402

try:
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    from cryptography.hazmat.primitives.kdf.hkdf import HKDF
    HAVE = True
except ImportError:
    HAVE = False
    print("skip  webpush crypto tests: python3-cryptography not installed")

LOG = []  # (path, headers, body)


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        LOG.append((self.path, dict(self.headers), self.rfile.read(n)))
        code = 410 if self.path.startswith("/gone") else 201
        self.send_response(code); self.send_header("Content-Length", "0"); self.end_headers()


def decrypt(body, ua_priv, auth):
    """RFC 8291 section 3, written from the spec."""
    salt, idlen = body[:16], body[20]
    as_pub, ct = body[21:21 + idlen], body[21 + idlen:]
    pt = lambda k: k.public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)  # noqa: E731
    shared = ua_priv.exchange(ec.ECDH(), ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), as_pub))
    ikm = HKDF(hashes.SHA256(), 32, auth, b"WebPush: info\0" + pt(ua_priv.public_key()) + as_pub).derive(shared)
    cek = HKDF(hashes.SHA256(), 16, salt, b"Content-Encoding: aes128gcm\0").derive(ikm)
    nonce = HKDF(hashes.SHA256(), 12, salt, b"Content-Encoding: nonce\0").derive(ikm)
    out = AESGCM(cek).decrypt(nonce, ct, None)
    return out[:out.rindex(b"\x02")]


def b64u(b):
    import base64
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


@unittest.skipUnless(HAVE, "python3-cryptography missing")
class T(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv = HTTPServer(("127.0.0.1", 0), H)
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()
        cls.url = "http://127.0.0.1:%d" % cls.srv.server_port

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()

    def setUp(self):
        LOG.clear()
        self.t = tempfile.TemporaryDirectory(); self.addCleanup(self.t.cleanup)
        self.vapid = ec.generate_private_key(ec.SECP256R1())
        pem = self.vapid.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                       serialization.NoEncryption()).decode()
        self.key = self.file("vapid.pem", pem)
        self.ua = ec.generate_private_key(ec.SECP256R1())
        self.auth = os.urandom(16)

    def file(self, name, text, mode=0o600):
        p = os.path.join(self.t.name, name)
        with open(p, "w") as f: f.write(text)
        os.chmod(p, mode)
        return p

    def sub(self, path):
        pub = self.ua.public_key().public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)
        return {"endpoint": self.url + path, "keys": {"p256dh": b64u(pub), "auth": b64u(self.auth)}}

    def ch(self, subs):
        return channels.parse_channels("webpush:%s:%s" % (self.file("subs.json", json.dumps(subs)), self.key))[0]

    def test_alert_and_recovered_decrypt(self):
        ch = self.ch([self.sub("/push/a")])
        ch.send("alert", "deadman: no ping for 36 min", "k1")
        ch.send("recovered", "deadman: pings again", "k1")
        self.assertEqual(len(LOG), 2)
        path, h, body = LOG[0]
        self.assertEqual((path, h["Content-Encoding"]), ("/push/a", "aes128gcm"))
        self.assertTrue(h["Authorization"].startswith("vapid t="))
        # the k= key in the header is the VAPID public key
        pub = self.vapid.public_key().public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)
        self.assertTrue(h["Authorization"].endswith(",k=" + b64u(pub)))
        m1 = json.loads(decrypt(body, self.ua, self.auth))
        m2 = json.loads(decrypt(LOG[1][2], self.ua, self.auth))
        self.assertEqual((m1["title"], m1["body"]), ("Deadman alert", "deadman: no ping for 36 min"))
        self.assertEqual((m2["title"], m2["body"]), ("Deadman recovered", "deadman: pings again"))

    def test_dead_subscription_reported_file_kept(self):
        subs = [self.sub("/gone/x"), self.sub("/push/b")]
        ch = self.ch(subs)
        before = open(ch.subs_file).read()
        with self.assertRaises(RuntimeError) as cm:
            ch.send("alert", "x", "k")
        self.assertIn("410", str(cm.exception))
        self.assertIn("dead subscription", str(cm.exception))
        self.assertEqual(len(LOG), 2)  # the live one still got its push
        self.assertEqual(open(ch.subs_file).read(), before)

    def test_secret_file_checks(self):
        real = self.file("ok.json", json.dumps([self.sub("/push/c")]))
        link = os.path.join(self.t.name, "link"); os.symlink(self.key, link)
        loose = self.file("loose.pem", open(self.key).read(), 0o640)
        for subs, key in ((real, link), (real, loose), (link, self.key), (self.file("l.json", "[]", 0o644), self.key)):
            with self.assertRaises(RuntimeError) as cm:
                channels.parse_channels("webpush:%s:%s" % (subs, key))[0].send("alert", "x", "k")
            self.assertNotIn("PRIVATE KEY", str(cm.exception))
        self.assertEqual(LOG, [])

    def test_empty_or_bad_subs(self):
        for text in ("[]", "{", "{}"):
            ch = channels.parse_channels("webpush:%s:%s" % (self.file("s.json", text), self.key))[0]
            with self.assertRaises(RuntimeError):
                ch.send("alert", "x", "k")

    def test_failing_webpush_leaves_others(self):
        d = os.path.join(self.t.name, "out")
        chs = [self.ch([self.sub("/gone/y")])] + channels.parse_channels("file:" + d)
        r = channels.deliver(chs, "alert", "x", "k")
        self.assertIsNotNone(r[chs[0].name]); self.assertIsNone(r["file:" + d])
        self.assertTrue(os.path.exists(os.path.join(d, "alert-k.txt")))

    def test_ntfy_refused(self):
        with self.assertRaises(ValueError) as cm:
            channels.parse_channels("file:/x,ntfy:/topic")
        self.assertIn("removed", str(cm.exception))

    def test_hc_refused_names_the_adr(self):
        with self.assertRaises(ValueError) as cm:
            channels.parse_channels("file:/x,hc:/url")
        self.assertIn("group-watch", str(cm.exception))
        self.assertNotIn("\n", str(cm.exception))

    def test_deadman_check_hc_one_stderr_line(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        env = dict(os.environ, DEADMAN_DIR=d, DEADMAN_CHANNELS="hc:/url")
        r = subprocess.run(["python3", "-I", os.path.join(os.path.dirname(channels.__file__), "deadman-check")],
                           env=env, capture_output=True, text=True)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(len(r.stderr.strip().splitlines()), 1)
        self.assertIn("group-watch", r.stderr)


if __name__ == "__main__":
    unittest.main()
