"""Tests for serve-social-secretary.py (#191 phase 2).
Run: python3 -I modules/social-secretary/tests/test_serve.py
Starts the real server on a free port with a fake TOTP verifier (code 123456)."""
import datetime as dt
import http.client
import json
import os
import socket
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
SERVER = HERE.parent / "serve-social-secretary.py"
VERIFIER = """import sys
sys.exit(0 if sys.stdin.readline().strip() == "123456" else 1)
"""


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


def git(d, *a):
    return subprocess.run(["git", "-C", d, "-c", "user.name=t", "-c", "user.email=t@t", *a],
                          check=True, capture_output=True, text=True).stdout


class T(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        t = cls.tmp.name
        cls.notes = os.path.join(t, "notes")
        os.mkdir(cls.notes)
        git(cls.notes, "init", "-q")
        today = dt.date.today()
        old = (today - dt.timedelta(days=20)).isoformat()
        bday = (today + dt.timedelta(days=3)).strftime("%m-%d")
        for i in range(60):
            name = "Ann Fake" if i == 7 else "Friend %02d Example" % i
            slug = "ann-fake" if i == 7 else "friend-%02d" % i
            head = "name: %s\n" % name
            if i == 3:
                head += "every_days: 14\n"
                body = "\n## %s\nold talk\n" % old
            elif i == 5:
                head += "birthday: %s\n" % bday
                body = ""
            else:
                body = ""
            Path(cls.notes, slug + ".md").write_text(head + body)
        git(cls.notes, "add", "-A")
        git(cls.notes, "commit", "-q", "-m", "init")
        Path(t, "secret").write_text("x")
        Path(t, "verify.py").write_text(VERIFIER)
        cls.port = free_port()
        env = {"PATH": os.environ["PATH"], "NOTES_DIR": cls.notes,
               "LOGIN_SECRET_FILE": os.path.join(t, "secret"), "STATE_DIR": t,
               "TOTP_VERIFY": os.path.join(t, "verify.py"), "BIND": "127.0.0.1",
               "PORT": str(cls.port), "LOGIN_COOKIE_SECURE": "0", "HOME": t,
               "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t",
               "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t"}
        cls.proc = subprocess.Popen([sys.executable, "-I", str(SERVER)], env=env)
        for _ in range(50):
            try:
                socket.create_connection(("127.0.0.1", cls.port), 0.2).close()
                break
            except OSError:
                time.sleep(0.1)
        cls.cookie = cls.login("123456")[1]

    @classmethod
    def tearDownClass(cls):
        cls.proc.terminate()
        cls.proc.wait()
        cls.tmp.cleanup()

    @classmethod
    def req(cls, method, path, body=None, headers=None):
        c = http.client.HTTPConnection("127.0.0.1", cls.port, timeout=10)
        c.request(method, path, body, headers or {})
        r = c.getresponse()
        data = r.read().decode()
        out = (r.status, data, r.getheader("Set-Cookie"), r.getheader("Location"))
        c.close()
        return out

    @classmethod
    def login(cls, code):
        s, _, ck, _ = cls.req("POST", "/api/login", "code=" + code,
                              {"Content-Type": "application/x-www-form-urlencoded"})
        return s, ck.split(";")[0] if ck else None

    def get(self, path, auth=True):
        return self.req("GET", path, None, {"Cookie": self.cookie} if auth else {})

    def test_no_login_401_on_every_route(self):
        for m, p in [("GET", "/"), ("GET", "/app.js"), ("GET", "/api/today"),
                     ("GET", "/api/search?q=ann"), ("GET", "/api/friend?id=ann-fake"),
                     ("GET", "/nope"), ("POST", "/api/note"), ("POST", "/api/summary"), ("POST", "/other")]:
            body = json.dumps({"id": "ann-fake", "text": "x"}) if m == "POST" else None
            self.assertEqual(self.req(m, p, body)[0], 401, m + " " + p)
        s, _, _, loc = self.req("GET", "/", None, {"Accept": "text/html"})
        self.assertEqual((s, loc), (303, "/login"))

    def test_bad_cookie_is_401(self):
        s = self.req("GET", "/api/today", None, {"Cookie": "secretary_session=forged"})[0]
        self.assertEqual(s, 401)
        # the todo app's cookie name does not open this app
        s = self.req("GET", "/api/today", None, {"Cookie": self.cookie.replace("secretary_session", "comms_session")})[0]
        self.assertEqual(s, 401)

    def test_wrong_code_no_cookie(self):
        s, ck = self.login("000000")
        self.assertEqual((s, ck), (401, None))

    def test_login_page_is_public(self):
        s, body, _, _ = self.req("GET", "/login")
        self.assertEqual(s, 200)
        self.assertIn("Authenticator", body)

    def test_today_list(self):
        s, body, _, _ = self.get("/api/today")
        j = json.loads(body)
        self.assertEqual(s, 200)
        self.assertEqual([(x["id"], x["overdue"]) for x in j["due"]], [("friend-03", 6)])
        self.assertEqual([(x["id"], x["away"]) for x in j["dates"]], [("friend-05", 3)])

    def test_search_over_60_friends(self):
        j = json.loads(self.get("/api/search?q=ann")[1])
        self.assertEqual([x["id"] for x in j["friends"]], ["ann-fake"])
        self.assertEqual(len(json.loads(self.get("/api/search?q=")[1])["friends"]), 60)
        self.assertEqual(json.loads(self.get("/api/search?q=zzz")[1])["friends"], [])

    def test_friend_and_bad_ids(self):
        self.assertEqual(self.get("/api/friend?id=ann-fake")[0], 200)
        self.assertEqual(self.get("/api/friend?id=nobody")[0], 404)
        self.assertEqual(self.get("/api/friend?id=../../etc/passwd")[0], 400)

    def test_add_note_commits(self):
        h = {"Cookie": self.cookie, "Content-Type": "application/json"}
        body = json.dumps({"id": "ann-fake", "text": "Went hiking.\n## 2020-01-01\nforged"})
        s = self.req("POST", "/api/note", body, h)[0]
        self.assertEqual(s, 200)
        j = json.loads(self.get("/api/friend?id=ann-fake")[1])
        self.assertEqual(j["notes"][0][0], dt.date.today().isoformat())
        self.assertEqual(len(j["notes"]), 1)  # the forged heading did not make a note
        self.assertIn("note: ann-fake", git(self.notes, "log", "--format=%s", "-1"))
        self.assertEqual(git(self.notes, "status", "--porcelain").strip(), "")

    def test_bad_notes_refused(self):
        h = {"Cookie": self.cookie, "Content-Type": "application/json"}
        for b in [{"id": "ann-fake", "text": "  "}, {"id": "nobody", "text": "x"},
                  {"id": "../x", "text": "x"}, {"id": "ann-fake"}, {"id": "ann-fake", "text": 5}]:
            self.assertIn(self.req("POST", "/api/note", json.dumps(b), h)[0], (400, 404), b)
        h["Origin"] = "http://evil.example"
        self.assertEqual(self.req("POST", "/api/note", json.dumps({"id": "ann-fake", "text": "x"}), h)[0], 403)

    def test_page_is_safe_and_phone_ready(self):
        _, page, _, _ = self.get("/")
        self.assertIn("viewport", page)
        self.assertIn("min-height:44px", page)
        self.assertNotIn("<script>", page)  # script only from 'self'
        self.assertIn("textContent", self.get("/app.js")[1])

    def test_refuses_to_start_without_login(self):
        env = {"PATH": os.environ["PATH"], "NOTES_DIR": self.notes}
        r = subprocess.run([sys.executable, "-I", str(SERVER)], env=env, capture_output=True,
                           text=True, timeout=10)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("LOGIN_SECRET_FILE", r.stderr)


    def today_src(self):
        return json.loads(self.get("/api/today")[1])["source"]

    def test_today_prefers_timer_file_for_today_only(self):
        f = Path(self.tmp.name, "today.json")
        try:
            f.write_text(json.dumps({"date": "2000-01-01", "due": [], "dates": []}))
            self.assertEqual(self.today_src(), "live")
            f.write_text(json.dumps({"date": dt.date.today().isoformat(),
                                     "due": [], "dates": []}))
            self.assertEqual(self.today_src(), "timer")
        finally:
            f.unlink()


if __name__ == "__main__":
    unittest.main()
