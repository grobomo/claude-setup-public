"""login_gate: second login step (TOTP) for comms-app (#261).

Plan: wiki/plans/todo-app-login.md. Off unless LOGIN_SECRET_FILE is set.
A correct 6-digit code (checked by modules/security/totp/totp-verify.py,
code on stdin, never argv) earns a random session token. The browser
keeps the token in a cookie; only its SHA-256 is stored (mode 600 file),
so a restart keeps the session and a leaked state file is no login.
Idle timeout and hard cap come from the caller. Fail closed: any error
while checking a code is a refusal, never a pass.
"""
import hashlib
import http.cookies
import json
import os
import secrets
import subprocess
import sys
import threading
import time

COOKIE = "comms_session"


class LoginGate:
    def __init__(self, secret_file, state_file, verifier, idle, cap,
                 totp_state=None, clock=time.time, cookie_name=COOKIE):
        self.cookie_name = cookie_name  # #1125: two apps on one host, two cookies
        self.secret_file = secret_file
        self.enabled = bool(secret_file)
        self.state_file = state_file
        self.totp_state = totp_state or state_file + ".totp"
        self.verifier, self.idle, self.cap, self.clock = verifier, idle, cap, clock
        self.lock = threading.Lock()
        self.sessions = {}  # sha256 hex -> [created, last_used]
        if self.enabled:
            self._load()

    def _load(self):
        try:
            with open(self.state_file, encoding="utf-8") as f:
                self.sessions = {k: [float(v[0]), float(v[1])]
                                 for k, v in json.load(f).items()}
        except (OSError, ValueError, TypeError, IndexError):
            self.sessions = {}  # unreadable = everyone logs in again

    def _save(self):
        tmp = self.state_file + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(self.sessions, f)
        os.replace(tmp, self.state_file)

    @staticmethod
    def _hash(token):
        return hashlib.sha256(token.encode()).hexdigest()

    def token_from(self, cookie_header):
        try:
            c = http.cookies.SimpleCookie(cookie_header or "")
        except http.cookies.CookieError:
            return ""
        return c[self.cookie_name].value if self.cookie_name in c else ""

    def valid(self, cookie_header):
        """True if the gate is off or the cookie holds a live session."""
        if not self.enabled:
            return True
        tok = self.token_from(cookie_header)
        if not tok:
            return False
        h, now = self._hash(tok), self.clock()
        with self.lock:
            s = self.sessions.get(h)
            if s is None:
                return False
            if now - s[1] > self.idle or now - s[0] > self.cap:
                del self.sessions[h]
                self._try_save()
                return False
            if now - s[1] > 60:  # slide the idle window, write rarely
                s[1] = now
                self._try_save()
            return True

    def _try_save(self):
        try:
            self._save()
        except OSError as e:
            print(f"login_gate: cannot save sessions: {e}", file=sys.stderr, flush=True)

    def login(self, code):
        """Return (result, token): result is ok, bad, locked or error."""
        try:
            r = subprocess.run(
                [sys.executable, "-I", self.verifier, "check", "--secret-file",
                 self.secret_file, "--state-file", self.totp_state,
                 "--no-owner-check"],
                input=(code or "")[:20] + "\n", capture_output=True,
                text=True, timeout=10)
        except (OSError, subprocess.SubprocessError):
            return "error", None
        if r.returncode == 1:
            return "bad", None
        if r.returncode == 3:
            return "locked", None
        if r.returncode != 0:
            return "error", None
        tok, now = secrets.token_urlsafe(32), self.clock()
        with self.lock:
            self.sessions = {k: v for k, v in self.sessions.items()
                             if now - v[1] <= self.idle and now - v[0] <= self.cap}
            self.sessions[self._hash(tok)] = [now, now]
            try:
                self._save()
            except OSError:
                del self.sessions[self._hash(tok)]
                return "error", None
        return "ok", tok

    def logout(self, cookie_header):
        """End the session in this cookie (no-op if unknown)."""
        tok = self.token_from(cookie_header)
        if not tok:
            return
        with self.lock:
            if self.sessions.pop(self._hash(tok), None) is not None:
                self._try_save()

    def clear_cookie(self, secure=True):
        return "%s=; Path=/; Max-Age=0; HttpOnly; SameSite=Strict%s" % (
            COOKIE, "; Secure" if secure else "")

    def forget_all(self):
        with self.lock:
            self.sessions = {}
            self._try_save()

    def cookie(self, token, secure=True):
        return "%s=%s; Path=/; Max-Age=%d; HttpOnly; SameSite=Strict%s" % (
            self.cookie_name, token, int(self.cap), "; Secure" if secure else "")


LOGIN_PAGE = """<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Log in</title><style>
body{font:1.1rem system-ui,sans-serif;margin:0;padding:1.5em 1em;max-width:22em;margin-inline:auto;background:#fff;color:#111}
input,button{font:inherit;width:100%;min-height:44px;box-sizing:border-box;margin:.4em 0;padding:.3em .6em}
p.e{color:#b71c1c}
@media(prefers-color-scheme:dark){body{background:#111;color:#eee}p.e{color:#ff8a80}input,button{background:#222;color:#eee;border:1px solid #666}}
</style></head><body><h1>Log in</h1>
<form method="post" action="/api/login">
<label for="c">Code from your Authenticator app</label>
<input id="c" name="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9 ]*" maxlength="8" autofocus required>
<button type="submit">Log in</button></form>@ERR@</body></html>"""
LOGIN_CSP = "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'"
