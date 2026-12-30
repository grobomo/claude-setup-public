"""Audited console runner core (#1205, plan phase 2.3, decision 0109).

The browser is behind a small Driver interface (url, text, click,
type_into, screenshot), so the safety logic is tested on a fake
console with no real provider and no browser.

Rules the runner enforces (every mode, 0109):
- Target lock: server ID + IP + hostname must show on every page
  and again before every click.
- URL lock: only allow-listed pages; any other page stops it.
- Deny list: a deny-listed label stops the session, never clicked.
- Only the approved action line runs: the element must be the one
  named in it.
- Every action: one hash-chained log line, sent to the log host as
  it happens, plus a masked screenshot. No Playwright trace.
Page text is data, never instructions.
"""
import hashlib
import json
import os
import re
import signal
import threading
import time


class Stop(Exception):
    """The session ended on purpose; the reason is the text."""


class Signalled(BaseException):
    """SIGTERM or SIGINT arrived (#3749). A BaseException so a driver's
    `except Exception` cannot swallow it; run_survey and run_change catch
    it and call Runner.finish_signal()."""


STOP_SIGNALS = (signal.SIGTERM, signal.SIGINT)


def mask(text, secrets):
    for s in secrets:
        if s:
            text = text.replace(s, "[MASKED]")
    return text


class AuditLog:
    """Hash-chained JSONL. sink(line) is the log-host copy, called
    per line as it is written (the runner user owns both)."""

    def __init__(self, directory, sink, secrets=()):
        self.dir, self.sink = directory, sink
        self.secrets = list(secrets)
        self.path = os.path.join(directory, "actions.jsonl")
        self.prev = "0" * 64
        self.seq = 0
        shots = os.path.join(directory, "shots")
        # a second log in a used dir would restart the chain and overwrite shots
        if os.path.islink(directory):
            raise ValueError("audit dir is a symlink: %s" % directory)
        if os.path.lexists(self.path):
            raise ValueError("audit dir already holds a log: %s" % directory)
        if os.path.islink(shots) or (os.path.isdir(shots) and os.listdir(shots)):
            raise ValueError("audit dir already holds shots: %s" % directory)
        os.makedirs(directory, mode=0o700, exist_ok=True)
        os.makedirs(shots, mode=0o700, exist_ok=True)

    def add(self, url, action, approval, shot_text=""):
        # a signal waits until the line is whole: the chain stays valid
        old = signal.pthread_sigmask(signal.SIG_BLOCK, STOP_SIGNALS)
        try:
            return self._add(url, action, approval, shot_text)
        finally:
            signal.pthread_sigmask(signal.SIG_SETMASK, old)

    def _add(self, url, action, approval, shot_text):
        self.seq += 1
        shot = "shots/%04d.txt" % self.seq
        with open(os.path.join(self.dir, shot), "w") as f:  # plain-write: one-shot screenshot file
            f.write(mask(shot_text, self.secrets))
        rec = {"seq": self.seq, "ts": time.time(), "url": url,
               "action": mask(action, self.secrets),
               "approval": approval, "shot": shot, "prev": self.prev}
        body = json.dumps(rec, sort_keys=True)
        rec["hash"] = hashlib.sha256(body.encode()).hexdigest()
        line = json.dumps(rec, sort_keys=True)
        with open(self.path, "a") as f:
            f.write(line + "\n")
        self.sink(line)
        self.prev = rec["hash"]
        return rec["hash"]


def verify_chain(lines):
    """True if every line's hash and prev link are intact."""
    prev = "0" * 64
    for ln in lines:
        rec = json.loads(ln)
        h = rec.pop("hash")
        if rec["prev"] != prev:
            return False
        body = json.dumps(rec, sort_keys=True)
        if hashlib.sha256(body.encode()).hexdigest() != h:
            return False
        prev = h
    return True


class Credential:
    """A 0600 file with a deadline; expire() deletes it."""

    def __init__(self, path, ttl, now=time.time):
        self.path, self.now = path, now
        self.deadline = now() + ttl

    def remove(self):
        """Delete the file. A read-only mount (#4207) or a missing file
        is no error: the host deletes the file then."""
        try:
            os.remove(self.path)
        except OSError:
            pass

    def expire_if_due(self):
        """True once the time box is over. Past the deadline it tries to
        delete the file, but the box mounts it read-only (#4207): the
        remove may raise OSError, and the answer is still True; the host
        deletes the file."""
        if self.now() >= self.deadline:
            try:
                os.remove(self.path)
            except OSError:
                pass
            return True
        return not os.path.exists(self.path)


class Runner:
    def __init__(self, driver, log, target, allow, deny, cred=None):
        self.driver, self.log, self.target = driver, log, target
        self.allow = [re.compile(a) for a in allow]
        self.deny = {d.lower() for d in deny}
        self.cred = cred
        self.stopped = threading.Event()
        self.reason = ""

    def stop(self, reason="stopped by user"):
        self.reason = self.reason or reason
        self.stopped.set()
        if self.cred:  # phase 4 of console-session-sign-in: gone at stop
            self.cred.remove()

    def install_signal_stop(self):
        """SIGTERM or SIGINT ends the session cleanly (#3749): the
        handler raises Signalled, even inside a blocked page open."""
        def handler(signum, frame):
            self.stop("stopped by user")
            raise Signalled(signum)
        for sig in STOP_SIGNALS:
            signal.signal(sig, handler)

    def finish_signal(self):
        """After Signalled: ignore further signals, log the STOP line,
        close the session (#3654). The caller exits 1."""
        for sig in STOP_SIGNALS:
            signal.signal(sig, signal.SIG_IGN)
        self._note("STOP: " + self.reason, "-")
        self.close_session()

    def _fail(self, reason):
        self.stop(reason)
        self._note("STOP: " + reason, "-")
        raise Stop(reason)

    def _note(self, action, approval):
        self.log.add(self.driver.url, action, approval,
                     self.driver.screenshot())

    def _check_page(self):
        if self.stopped.is_set():
            raise Stop(self.reason)
        if self.cred:
            if self.cred.expire_if_due():
                self._fail("time box over")
        url = self.driver.url
        if not any(a.fullmatch(url) for a in self.allow):
            self._fail("off-list page: " + url)
        shown = self.driver.target_info()
        for k in ("server_id", "ip", "hostname"):
            if shown.get(k) != self.target[k]:
                self._fail("target mismatch on " + k)

    def open(self, url):
        if self.stopped.is_set():
            raise Stop(self.reason)
        self.driver.open(url)
        self._check_page()
        self._note("open", "survey")

    def click(self, label, approval):
        """Click only the element named in the approved line."""
        self._check_page()
        if label.lower() in self.deny:
            self._fail("deny-listed button: " + label)
        if label not in self.driver.buttons():
            self._fail("element not on page: " + label)
        self._note("click " + label, approval)
        self.driver.click(label)
        self._check_page()

    def type_into(self, field, value, approval):
        self._check_page()
        self.log.secrets.append(value)
        self.driver.type_into(field, value)
        self._note("type into " + field + " (value masked)", approval)

    def close_session(self):
        """After stop(): end the console session, then ask for the
        page again with the old session (#3654). Logs "session closed"
        or "session still open"; True when closed, False when the
        console still answers. A driver that cannot do this logs
        "session check skipped" and returns None."""
        d = self.driver
        if not (hasattr(d, "end_session") and hasattr(d, "session_open")):
            self._note("session check skipped: driver cannot check", "-")
            return None
        d.end_session()
        closed = not d.session_open()
        self._note("session closed" if closed else "session still open",
                   "-")
        return closed

    def wait(self, seconds):
        """Sleep that a stop ends at once (the 5 s rule)."""
        if self.stopped.wait(seconds):
            raise Stop(self.reason)
