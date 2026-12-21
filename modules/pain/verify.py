"""Sensor re-check after a runbook (#1785, Phase 3 step 4). Stdlib only.

check(post, case, row, sensor_dir): case is in state `verifying`.
- The kind's `sensor` (catalog.json) names an executable in sensor_dir (default
  PAIN_SENSOR_DIR, else modules/pain/sensors). Exit 0 = the pain is gone.
- Cleared -> the case is closed. Not cleared (non-zero, missing, timeout) ->
  state `diagnosing` (step 5 takes it). Only the sensor decides, never the
  runbook's exit code.
- No sensor for the kind (null): the case stays `verifying`; the real sensors
  read live data and come with Phase 4/5.
post(path, body) -> (status, json); the responder passes its hub client.
"""
import os, re, subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
SENSOR_TIMEOUT = 60


def cleared(name, case_id, sensor_dir):
    if not re.match(r"^[a-z0-9-]+$", name or ""):
        return False
    path = os.path.join(sensor_dir, name)
    if not os.path.isfile(path):
        return False
    try:
        return subprocess.run([path, case_id], stdin=subprocess.DEVNULL, capture_output=True,
                              timeout=SENSOR_TIMEOUT).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def check(post, case, row, sensor_dir=None):
    """Returns closed, diagnosing, waiting (no sensor) or skip (someone else moved the case)."""
    name = (row or {}).get("sensor")
    if name is None:
        return "waiting"
    sensor_dir = sensor_dir or os.environ.get("PAIN_SENSOR_DIR") or os.path.join(HERE, "sensors")
    if cleared(name, case["id"], sensor_dir):
        st, _ = post("/cases/%s/close" % case["id"], {"resolution": "sensor %s cleared" % name})
        return "closed" if st == 200 else "skip"
    st, _ = post("/cases/%s/state" % case["id"], {"state": "diagnosing", "expect": "verifying"})
    return "diagnosing" if st == 200 else "skip"
