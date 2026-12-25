#!/usr/bin/env python3
"""approve: request, confirm and check one approval. (#249 part 2)

  approve.py request --id ID --text TEXT   -> pending request; pushes
                                              via the notify file, if any
  approve.py confirm --id ID               -> 6-digit code typed on the
                                              terminal (hidden), verified
  approve.py check --id ID --text TEXT [--consume]
                                           -> exit 0 only if a fresh
                                              record matches the text

A record exists only after totp-verify accepted a code for that exact
request, so "record present" = the phone owner said yes to this text.
The text is bound by sha256; a different text never matches.
Exit: 0 ok, 1 refused (wrong code, no/old/other record), 2 usage or
unsafe files, 3 locked out (from totp-verify). Fails closed.

Run as root on a root-owned dir (plan: wiki/plans/totp-approval.md);
nothing installs it yet. The dir must be owned by root and not
writable by group/others (--no-owner-check for tests only), else a
user could forge a record. Env for tests: APPROVE_NOW (unix time).
"""
import argparse
import getpass
import hashlib
import json
import os
import re
import shlex
import stat
import subprocess
import sys
import time

REQUEST_TTL = 600   # seconds a request can be confirmed
RECORD_TTL = 600    # seconds a record can be used
VERIFIER = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                        "totp-verify.py")


def mlog(kind, level, rid, msg):
    """Master-log line (#2984), best effort: never changes the result.
    msg is fixed text: never the code, the secret or the request text.
    MASTER_LOG_CMD overrides the writer (tests, installed copies)."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "..",
        "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "totp", kind, str(level), rid, msg],
                       timeout=10, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, check=False)
    except Exception:
        pass


def now():
    return float(os.environ.get("APPROVE_NOW") or time.time())


def sha(text):
    return hashlib.sha256(text.encode()).hexdigest()


def safe_id(i):
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,40}", i):
        raise ValueError("id must be 1-40 chars of A-Z a-z 0-9 _ -")
    return i


def check_dir(d, owner_check):
    st = os.stat(d)
    if not stat.S_ISDIR(st.st_mode):
        raise ValueError("%s is not a directory" % d)
    if st.st_mode & 0o022:
        raise ValueError("dir writable by group/others")
    if owner_check and st.st_uid != 0:
        raise ValueError("dir not owned by root")


def write_json(path, obj):
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(obj, f)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def load(path):
    with open(path) as f:
        return json.load(f)


def notify(a, rid, text):
    """Best-effort push (#249 part 4): run the command in the notify
    file (no shell), message on stdin. Channel-agnostic: ntfy is
    `curl -s --data-binary @- URL`. The file must be root-owned and not
    group/other-writable, else it is skipped (it runs as root).
    A missing or unreadable file means no push. Never fails the request."""
    p = a.notify_file
    try:
        st = os.stat(p)
    except OSError:  # missing, or a root-only dir (#1241): no push
        return
    if st.st_mode & 0o022 or (not a.no_owner_check and st.st_uid != 0):
        print("approve: notify file unsafe, skipped", file=sys.stderr)
        return
    try:
        cmd = shlex.split(open(p).read())
        if cmd:
            subprocess.run(cmd, input="Approve %s? %s\n" % (rid, text),
                           text=True, timeout=10, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, check=True)
    except Exception as e:
        print("approve: notify failed (%s)" % type(e).__name__,
              file=sys.stderr)


def cmd_request(a):
    rid = safe_id(a.id)
    p = os.path.join(a.dir, rid + ".req")
    if any(os.path.exists(os.path.join(a.dir, rid + e))
           for e in (".req", ".ok", ".ok.used")):
        raise ValueError("id already used")
    write_json(p, {"id": rid, "text": a.text, "sha256": sha(a.text),
                   "created": now()})
    notify(a, rid, a.text)
    print(rid)
    return 0


def read_code(a):
    if a.stdin:  # tests only: a pipe is readable by whoever runs it
        return sys.stdin.readline().strip()
    return getpass.getpass("Code for the request above: ").strip()


def cmd_confirm(a):
    rid = safe_id(a.id)
    p = os.path.join(a.dir, rid + ".req")
    req = load(p)
    if now() - req["created"] > REQUEST_TTL:
        print("approve: request expired", file=sys.stderr)
        return 1
    if req["sha256"] != sha(req["text"]):
        raise ValueError("request file altered")
    # Show what is being approved, so the owner signs this text only.
    print("Request %s: %s" % (rid, req["text"]), file=sys.stderr)
    cmd = [sys.executable, "-I", VERIFIER, "check",
           "--secret-file", a.secret_file, "--state-file", a.state_file]
    if a.no_owner_check:
        cmd.append("--no-owner-check")
    rc = subprocess.run(cmd, input=read_code(a) + "\n", text=True).returncode
    if rc == 0:
        mlog("totp.approved", 1, rid, "approval confirmed")
    elif rc == 1:
        mlog("totp.refused", 2, rid, "wrong code")
    elif rc == 3:
        mlog("totp.refused", 2, rid, "locked out")
    else:
        mlog("totp.failed", 2, rid, "verifier error")
    if rc != 0:
        return rc if rc in (1, 3) else 2
    write_json(os.path.join(a.dir, rid + ".ok"),
               {"id": rid, "sha256": req["sha256"], "approved": now()})
    os.unlink(p)  # a request is confirmed once
    return 0


def cmd_check(a):
    rid = safe_id(a.id)
    p = os.path.join(a.dir, rid + ".ok")
    try:
        rec = load(p)
    except FileNotFoundError:
        return 1
    if rec.get("id") != rid or rec.get("sha256") != sha(a.text):
        return 1
    if not 0 <= now() - rec["approved"] <= RECORD_TTL:
        return 1
    if a.consume:
        try:
            os.rename(p, p + ".used")  # atomic: only one caller wins
        except FileNotFoundError:
            return 1
    return 0


def main(argv):
    ap = argparse.ArgumentParser(prog="approve")
    ap.add_argument("--dir", default="/var/lib/claude-approve")
    ap.add_argument("--no-owner-check", action="store_true")
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("request")
    r.add_argument("--id", required=True)
    r.add_argument("--text", required=True)
    r.add_argument("--notify-file", default="/etc/claude-approve/notify")
    c = sub.add_parser("confirm")
    c.add_argument("--id", required=True)
    c.add_argument("--secret-file", default="/etc/claude-approve/secret")
    c.add_argument("--state-file",
                   default="/var/lib/claude-approve/state")
    c.add_argument("--stdin", action="store_true")
    k = sub.add_parser("check")
    k.add_argument("--id", required=True)
    k.add_argument("--text", required=True)
    k.add_argument("--consume", action="store_true")
    a = ap.parse_args(argv)
    try:
        check_dir(a.dir, not a.no_owner_check)
        return {"request": cmd_request, "confirm": cmd_confirm,
                "check": cmd_check}[a.cmd](a)
    except Exception as e:  # fail closed
        print("approve: %s" % e, file=sys.stderr)
        if a.cmd == "confirm":
            mlog("totp.failed", 2, str(a.id)[:40], "internal error: %s"
                 % type(e).__name__)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
