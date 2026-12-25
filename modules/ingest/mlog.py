"""mlog: write one master-log line for the ingest part (#2979, part of #1728).
Calls tools/master-log (or $MASTER_LOG_CMD) and ignores every failure: the log must never
break ingest."""
import os
import subprocess

_DEFAULT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools", "master-log")


def log(kind, level, subject, msg):
    cmd = os.environ.get("MASTER_LOG_CMD") or _DEFAULT
    try:
        subprocess.run([cmd, "add", "ingest", "ingest." + kind, str(level), str(subject), str(msg)],
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=10, check=False)
    except Exception:  # noqa: BLE001  any failure, even a missing file
        pass
