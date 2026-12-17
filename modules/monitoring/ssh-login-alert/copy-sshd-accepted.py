#!/usr/bin/env python3
"""copy-sshd-accepted.py: copy ONLY sshd "Accepted ..." lines to a file.

Runs as root from a timer (copy-sshd-accepted.timer, #370). Root can
read the whole journal; the alert account cannot (and should not: the
journal holds much more). So this copies the one kind of line the
login alert needs into a file that account may read, as JSON lines:
  {"__CURSOR": ..., "__REALTIME_TIMESTAMP": usec, "MESSAGE": "Accepted ..."}
Nothing else is copied: no other field, no other message.

Cursor: DIR/cursor (journalctl's own bookmark), saved after the lines
are appended. A crash between the two repeats a line (the alert
tolerates a duplicate; a miss it would not).
Size: the file is trimmed to the newest KEEP lines once over MAXBYTES.
Files are created with the dir's group (setgid dir, set by the
installer) and mode 0640.

Env (tests): JOURNALCTL, DIR (default /var/lib/claude-sshd-accepted).
Exit: 0 ok, 1 journalctl failed.
"""
import json, os, re, subprocess, sys

ACCEPTED = re.compile(r"^Accepted \S+ for \S+ from \S+ port \d+")
MAXBYTES = 1 << 20
KEEP = 2000


def write_atomic(path, text):
    """#1095: PATH.tmp, fsync, rename: a full disk leaves PATH whole."""
    tmp = path + ".tmp"
    try:
        with open(tmp, "w") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except OSError:
        try:
            os.remove(tmp)
        except OSError:
            pass
        raise


def trim(path):
    if os.path.getsize(path) <= MAXBYTES:
        return
    lines = open(path).read().splitlines()[-KEEP:]
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o640)
    with os.fdopen(fd, "w") as f:
        f.write("\n".join(lines) + "\n")
    os.replace(tmp, path)


def main():
    d = os.environ.get("DIR", "/var/lib/claude-sshd-accepted")
    jctl = os.environ.get("JOURNALCTL", "journalctl")
    cfile, out = os.path.join(d, "cursor"), os.path.join(d, "accepted.jsonl")
    os.umask(0o027)
    cursor = open(cfile).read().strip() if os.path.exists(cfile) else ""
    args = [jctl, "-u", "sshd", "-o", "json", "--no-pager"]
    args += ["--after-cursor=" + cursor] if cursor else ["--since", "-7 days"]
    r = subprocess.run(args, capture_output=True, text=True, timeout=120)
    if r.returncode != 0:
        print("copy-sshd-accepted: journalctl failed: " + r.stderr.strip()[:200],
              file=sys.stderr)
        return 1
    last, keep = "", []
    for line in r.stdout.splitlines():
        try:
            e = json.loads(line)
        except ValueError:
            continue
        last = e.get("__CURSOR") or last
        m = e.get("MESSAGE")
        if isinstance(m, str) and ACCEPTED.match(m):
            keep.append(json.dumps({"__CURSOR": e.get("__CURSOR", ""),
                                    "__REALTIME_TIMESTAMP": e.get("__REALTIME_TIMESTAMP", "0"),
                                    "MESSAGE": m}))
    if keep:
        fd = os.open(out, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o640)
        with os.fdopen(fd, "a") as f:
            f.write("\n".join(keep) + "\n")
        trim(out)
    if last:
        write_atomic(cfile, last)
    elif not os.path.exists(out):  # first run, nothing yet: file exists = "unit works"
        os.close(os.open(out, os.O_WRONLY | os.O_CREAT, 0o640))
    return 0


if __name__ == "__main__":
    sys.exit(main())
