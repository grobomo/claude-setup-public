"""Log-host sender for the console runner (#1295, phase 2.3b).

Replaces the sink function: each audit line goes to syslog, tag
"console-runner", facility local1. The server's existing rsyslog
forwarding (wiki/plans/log-forwarding.md, mutual TLS) carries it to
the log host; nothing new listens or sends. On the log host,
lines_from_syslog() pulls the audit lines back out of the received
file and console_runner.verify_chain() checks them.
"""
import argparse
import hashlib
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


def own_session(local, received):
    """The part of a received file that holds this session's chain.
    A copy can hold several sessions, each starting again at seq 1
    (prev = 64 zeros). Start at the first received line equal to the
    first local line and stop where the next session begins (a later
    line with seq 1). No such first line: empty list (compare then
    names seq 1)."""
    try:
        start = received.index(local[0])
    except ValueError:
        return []
    end = len(received)
    for j in range(start + 1, len(received)):
        if _seq(received[j], 0) == 1:
            end = j
            break
    return received[start:end]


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


def chain_break(lines):
    """None when every line's hash and prev link verify (same rule as
    console_runner.verify_chain, which -I cannot import), else the seq
    of the first broken line. A line that is not JSON or has no
    hash/prev field raises ValueError naming its position."""
    prev = "0" * 64
    for n, ln in enumerate(lines, 1):
        try:
            rec = json.loads(ln)
            h = rec.pop("hash")
            p = rec["prev"]
        except (ValueError, KeyError, TypeError, AttributeError):
            raise ValueError("line %d has no usable hash or prev" % n)
        body = json.dumps(rec, sort_keys=True)
        if p != prev or hashlib.sha256(body.encode()).hexdigest() != h:
            return rec.get("seq", n)
        prev = h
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
    seq = compare(local, own_session(local, received))
    if seq is not None:
        print("MISMATCH: first differing seq %s (local %d lines, "
              "received %d)" % (seq, len(local),
                           len(own_session(local, received))))
        return 1
    try:
        broken = chain_break(local)
    except ValueError as e:
        print("check: %s" % e, file=sys.stderr)
        return 2
    if broken is not None:
        print("MISMATCH: hash chain broken at seq %s (the received copy "
              "matches the local log, so the log itself is broken)" % broken)
        return 1
    last = json.loads(local[-1])["hash"]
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
