#!/usr/bin/env python3
"""totp-verify: check a 6-digit TOTP code (RFC 6238), stdlib only. (#249)

  totp-verify.py check --secret-file F --state-file S   (code on stdin)
  totp-verify.py new-secret                  (prints secret + otpauth URI)

Exit: 0 code accepted, 1 wrong code or replay, 2 usage / unsafe files,
3 locked out after too many wrong codes. Fails closed: any error is
non-zero. Meant to run as root on root-owned files (plan:
wiki/plans/totp-approval.md); nothing installs it yet.

Rules (RFC 6238 and RFC 4226 sec 7): SHA-1, 30 s step, 6 digits,
window +-1 step; a code is accepted once (state keeps the last
accepted time-step counter, later or equal counters are replays);
5 wrong codes lock for 15 min (only a successful check clears the
count, so a lock cannot be waited out by guessing). The secret file
must be owned by root and not readable by others (--no-owner-check
for tests only). Env: TOTP_NOW (tests: fixed unix time).
"""
import argparse
import base64
import fcntl
import hashlib
import hmac
import json
import os
import re
import secrets
import stat
import struct
import sys
import time

STEP, DIGITS, WINDOW = 30, 6, 1
MAX_FAILS, LOCK_SECONDS = 5, 900


def hotp(key, counter):
    mac = hmac.new(key, struct.pack(">Q", counter), hashlib.sha1).digest()
    off = mac[-1] & 0x0F
    num = struct.unpack(">I", mac[off:off + 4])[0] & 0x7FFFFFFF
    return str(num % 10 ** DIGITS).zfill(DIGITS)


def load_secret(path, owner_check=True):
    st = os.stat(path)
    if not stat.S_ISREG(st.st_mode):
        raise ValueError("secret is not a regular file")
    if st.st_mode & 0o077:
        raise ValueError("secret file readable by group/others")
    if owner_check and st.st_uid != 0:
        raise ValueError("secret file not owned by root")
    text = open(path).read().strip().replace(" ", "").upper()
    if not re.fullmatch(r"[A-Z2-7]{16,}", text):
        raise ValueError("secret is not base32 (16+ chars)")
    return base64.b32decode(text + "=" * (-len(text) % 8))


def read_state(path):
    try:
        with open(path) as f:
            s = json.load(f)
        return {"last": int(s["last"]), "fails": int(s["fails"]),
                "locked_until": float(s["locked_until"])}
    except FileNotFoundError:
        return {"last": -1, "fails": 0, "locked_until": 0.0}


def write_state(path, s):
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(s, f)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def check(key, code, state_path, now):
    """Return exit code 0/1/3; updates the state file."""
    lock = os.open(state_path + ".lock", os.O_CREAT | os.O_RDWR, 0o600)
    fcntl.flock(lock, fcntl.LOCK_EX)
    s = read_state(state_path)
    if now < s["locked_until"]:
        return 3
    base = int(now // STEP)
    hit = None
    for c in range(base - WINDOW, base + WINDOW + 1):  # no early exit
        if hmac.compare_digest(hotp(key, c), code) and hit is None:
            hit = c
    if hit is not None and hit > s["last"]:
        write_state(state_path, {"last": hit, "fails": 0, "locked_until": 0.0})
        return 0
    s["fails"] += 1
    if s["fails"] >= MAX_FAILS:
        s["locked_until"] = now + LOCK_SECONDS
        s["fails"] = 0
    write_state(state_path, s)
    return 1


def main(argv):
    ap = argparse.ArgumentParser(prog="totp-verify")
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("check")
    c.add_argument("--secret-file", required=True)
    c.add_argument("--state-file", required=True)
    c.add_argument("--no-owner-check", action="store_true")
    n = sub.add_parser("new-secret")
    n.add_argument("--issuer", default="claude-setup")
    n.add_argument("--account", default="approver")
    a = ap.parse_args(argv)
    if a.cmd == "new-secret":
        sec = base64.b32encode(secrets.token_bytes(20)).decode()
        print(sec)
        print("otpauth://totp/%s:%s?secret=%s&issuer=%s"
              % (a.issuer, a.account, sec, a.issuer))
        return 0
    try:
        key = load_secret(a.secret_file, not a.no_owner_check)
        code = sys.stdin.readline().strip().replace(" ", "")
        now = float(os.environ.get("TOTP_NOW") or time.time())
        if not re.fullmatch(r"\d{6}", code):
            code = ""  # still counts as a wrong try
        return check(key, code, a.state_file, now)
    except Exception as e:  # fail closed, say why on stderr only
        print("totp-verify: %s" % e, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
