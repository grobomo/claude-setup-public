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
import threading
import time


class Stop(Exception):
    """The session ended on purpose; the reason is the text."""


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
        os.makedirs(os.path.join(directory, "shots"), exist_ok=True)

    def add(self, url, action, approval, shot_text=""):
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

    def expire_if_due(self):
        if self.now() >= self.deadline and os.path.exists(self.path):
            os.remove(self.path)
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
            self.cred.expire_if_due()
            if not os.path.exists(self.cred.path):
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
