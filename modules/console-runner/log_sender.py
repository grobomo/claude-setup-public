"""Log-host sender for the console runner (#1295, phase 2.3b).

Replaces the sink function: each audit line goes to syslog, tag
"console-runner", facility local1. The server's existing rsyslog
forwarding (wiki/plans/log-forwarding.md, mutual TLS) carries it to
the log host; nothing new listens or sends. On the log host,
lines_from_syslog() pulls the audit lines back out of the received
file and console_runner.verify_chain() checks them.
"""
import argparse
import json
import sys
import syslog

TAG = "console-runner"
MARK = TAG + ": "


class SyslogSink:
    def __init__(self, write=None):
        self._write = write or self._real
        if write is None:
            syslog.openlog(TAG, 0, syslog.LOG_LOCAL1)

    @staticmethod
    def _real(line):
        syslog.syslog(syslog.LOG_INFO, line)

    def __call__(self, line):
        if "\n" in line:
            raise ValueError("audit line must be one line")
        self._write(line)


def lines_from_syslog(text):
    """Audit lines out of a received syslog file (other tags and
    non-JSON text are skipped)."""
    out = []
    for ln in text.splitlines():
        i = ln.find(MARK)
        if i >= 0 and ln[i + len(MARK):].startswith("{"):
            out.append(ln[i + len(MARK):])
    return out


def _seq(line, default):
    try:
        return json.loads(line).get("seq", default)
    except (ValueError, AttributeError):
        return default


def compare(local, received):
    """None when the two line lists match, else the first seq that
    differs (a dropped last line names its seq, an extra line the
    seq it claims)."""
    for i in range(max(len(local), len(received))):
        a = local[i] if i < len(local) else None
        b = received[i] if i < len(received) else None
        if a != b:
            return _seq(a if a is not None else b, i + 1)
    return None


def check(argv):
    ap = argparse.ArgumentParser(prog="log_sender.py check")
    ap.add_argument("--local", required=True)
    ap.add_argument("--received", required=True)
    ap.add_argument("--final")
    a = ap.parse_args(argv)
    try:
        with open(a.local) as f:
            local = [x for x in f.read().splitlines() if x]
        with open(a.received, errors="replace") as f:
            received = lines_from_syslog(f.read())
    except OSError as e:
        print("check: cannot read %s" % e.filename, file=sys.stderr)
        return 2
    if not local:
        print("check: local log is empty (%s): nothing to compare" % a.local,
              file=sys.stderr)
        return 2
    seq = compare(local, received)
    if seq is not None:
        print("MISMATCH: first differing seq %s (local %d lines, "
              "received %d)" % (seq, len(local), len(received)))
        return 1
    try:
        last = json.loads(local[-1])["hash"]
    except (ValueError, KeyError, TypeError):
        print("check: local log last line has no hash", file=sys.stderr)
        return 2
    if a.final and a.final != last:
        print("MISMATCH: final hash %s is not the last hash %s"
              % (a.final, last))
        return 1
    print("OK: %d lines, last hash %s" % (len(local), last))
    return 0


if __name__ == "__main__":
    if sys.argv[1:2] == ["check"]:
        sys.exit(check(sys.argv[2:]))
    print("usage: log_sender.py check --local L --received R "
          "[--final HASH]", file=sys.stderr)
    sys.exit(2)
