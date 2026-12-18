"""Log-host sender for the console runner (#1295, phase 2.3b).

Replaces the sink function: each audit line goes to syslog, tag
"console-runner", facility local1. The server's existing rsyslog
forwarding (wiki/plans/log-forwarding.md, mutual TLS) carries it to
the log host; nothing new listens or sends. On the log host,
lines_from_syslog() pulls the audit lines back out of the received
file and console_runner.verify_chain() checks them.
"""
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
