"""Sensor re-check after a runbook (#1785, Phase 3 step 4). Stdlib only.

check(post, case, row, sensor_dir): case is in state `verifying`.
- The kind's `sensor` (catalog.json) names an executable in sensor_dir (default
  PAIN_SENSOR_DIR, else modules/pain/sensors). Exit 0 = the pain is gone.
- Cleared -> the case is closed. Not cleared (non-zero, missing, timeout) ->
  state `diagnosing` (step 5 takes it). Only the sensor decides, never the
  runbook's exit code.
- No sensor for the kind (null, or a kind not in the catalog): check() says
  `waiting`; quiet_close() closes the case once last_ts (else opened_at) is
  older than PAIN_QUIET_CLOSE_S (#3510). A repeat moves last_ts, so it stays.
post(path, body) -> (status, json); the responder passes its hub client.

Inputs (#2300, Phase 3 step 5, ADR 0185): with an inputs dir (env PAIN_INPUTS_DIR)
each sensor gets its PAIN_*_FILE paths as INPUTS/<name> (INPUT_FILES below), plus
PAIN_MEMINFO_FILE (default /proc/meminfo). PAIN_DATA_DIR is the real log dir and
comes from the unit's env. A file that is missing, older than its max age or
dated in the future is bad input: the sensor is not run and the pain is never
"cleared". Without an inputs dir nothing changes.

Good event (#3091): a close that the hub accepts (200) writes one level-1
master-log line pain/good.case.closed, subject = case id, msg names the
sensor. The hub refuses a second close of a case (409), so a repeat writes
none. Best effort: logging never changes the result.
"""
import os, re, subprocess, time

HERE = os.path.dirname(os.path.abspath(__file__))
SENSOR_TIMEOUT = 60
# Quiet close (#3510): a verifying case of a kind with no sensor is closed once
# it has had no repeat for this long (seconds). Under 3600 on purpose.
PAIN_QUIET_CLOSE_S = int(os.environ.get("PAIN_QUIET_CLOSE_S") or 1800)

# sensor -> [(env var, file name in the inputs dir, max age in seconds)].
# Matches "Inputs" in wiki/plans/rebuild-phase-3-sensor-inputs.md; the file
# names are the producer names of tools/fill-pain-inputs.
INPUT_FILES = {
    "bad-post": [("PAIN_COMMENTS_FILE", "bad-post", 300)],
    "canary-touched": [("PAIN_CANARY_SCAN_FILE", "canary-touched", 300)],
    "ci-failing": [("PAIN_CI_RUNS_FILE", "ci-failing", 300)],
    "data-wiped": [("PAIN_BASELINE_FILE", "data-wiped-baseline", 86400)],
    "duplicate-post": [("PAIN_POSTS_FILE", "duplicate-post", 300)],
    "guard-refused": [("PAIN_GUARD_FILE", "guard-refused", 300)],
    "idle-with-work": [("PAIN_IDLE_FILE", "idle-with-work", 120)],
    "main-red": [("PAIN_MAIN_RUNS_FILE", "main-red", 300)],
    "past-due": [("PAIN_DEADLINES_FILE", "past-due", 600)],
    "planner-raised": [("PAIN_PLANNER_PAINS_FILE", "planner-raised", 300)],
    "planner-starved": [("PAIN_PLANNER_FILE", "planner-starved", 300)],
    "session-overrun": [("PAIN_PS_FILE", "session-overrun", 120)],
    "state-mismatch": [("PAIN_BOARD_FILE", "state-mismatch-board", 300),
                       ("PAIN_HUB_TASKS_FILE", "state-mismatch-hub-tasks", 300)],
    "tool-crash": [("PAIN_TOOL_RESULT_FILE", "tool-crash", 120)],
    "unchecked-push": [("PAIN_PUSHES_FILE", "unchecked-push", 300)],
    "unread-attachment": [("PAIN_ATTACHMENTS_FILE", "unread-attachment", 300)],
    "unsaved-work": [("PAIN_HANDOFF_FILE", "unsaved-work-handoff", 300),
                     ("PAIN_LAST_RUN_FILE", "unsaved-work-last-run", 300)],
    "verdict-invalid": [("PAIN_VERDICTS_FILE", "verdict-invalid", 300)],
    "worker-pr-stale": [("PAIN_PRS_FILE", "worker-pr-stale", 300)],
    "worker-unsaved": [("PAIN_JOURNAL_FILE", "worker-unsaved", 300)],
    # Card ND of #1728: these 4 had no row, so every pass said "would raise".
    "master-log-health": [("PAIN_MASTER_LOG_HEALTH_FILE", "master-log-health", 300)],
    "predictor-drift": [("PAIN_PREDICTOR_SCORES_FILE", "predictor-drift-scores", 300)],
    "detached-job-stale": [("PAIN_DETACHED_JOBS_FILE", "detached-jobs", 300)],
    "hook-deny-repeat": [("PAIN_HOOK_DENIALS_FILE", "hook-denials", 300)],
}

# Sensors with no INPUT_FILES row, and why (card ND of #1728). The guard
# tests/pain/test_sensor_inputs_nd.py fails for a catalog sensor in neither.
NO_INPUT = {
    "producer-heartbeat": "reads the writer's own .heartbeat (heartbeat_path), not a producer file",
    "resource-oom": "reads the live /proc/meminfo (PAIN_MEMINFO_FILE), always set by input_env",
    "chain-unsealed": "reads rewards/seal.json (PAIN_SEAL_FILE) that scorer/tick.py writes, set by the unit env",
}


HEARTBEAT_NAME = ".heartbeat"  # tools/fill-pain-inputs touches it after each run


def heartbeat_path(inputs_dir):
    """PAIN_HEARTBEAT_FILE, else INPUTS_DIR/.heartbeat (#3126). No age check:
    the producer-heartbeat sensor judges the age itself."""
    return os.environ.get("PAIN_HEARTBEAT_FILE") or os.path.join(inputs_dir, HEARTBEAT_NAME)


def input_env(name, inputs_dir, now=None):
    """(env additions, None) when every input of the sensor is fresh, else (None, why)."""
    now = time.time() if now is None else now
    env = {"PAIN_MEMINFO_FILE": os.environ.get("PAIN_MEMINFO_FILE") or "/proc/meminfo"}
    if name == "producer-heartbeat":
        env["PAIN_HEARTBEAT_FILE"] = heartbeat_path(inputs_dir)
    for var, fname, max_age in INPUT_FILES.get(name, []):
        path = os.path.join(inputs_dir, fname)
        try:
            mtime = os.stat(path).st_mtime
        except OSError:
            return None, "%s missing" % fname
        if mtime > now:
            return None, "%s dated in the future" % fname
        if now - mtime > max_age:
            return None, "%s stale (older than %ds)" % (fname, max_age)
        env[var] = path
    return env, None


def cleared(name, case_id, sensor_dir, inputs_dir=None, now=None):
    if not re.match(r"^[a-z0-9-]+$", name or ""):
        return False
    path = os.path.join(sensor_dir, name)
    if not os.path.isfile(path):
        return False
    inputs_dir = inputs_dir or os.environ.get("PAIN_INPUTS_DIR")
    env = None
    if inputs_dir:
        add, _why = input_env(name, inputs_dir, now)
        if add is None:
            return False  # bad input: never healthy
        env = dict(os.environ, **add)
    try:
        return subprocess.run([path, case_id], stdin=subprocess.DEVNULL, capture_output=True,
                              timeout=SENSOR_TIMEOUT, env=env).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def _log_good(case_id, sensor):
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(HERE, "..", "..", "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "pain", "good.case.closed", "1", str(case_id),
                        "case %s closed: sensor %s cleared" % (case_id, sensor)],
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except (OSError, subprocess.SubprocessError):
        pass


def check(post, case, row, sensor_dir=None):
    """Returns closed, diagnosing, waiting (no sensor) or skip (someone else moved the case)."""
    name = (row or {}).get("sensor")
    if name is None:
        return "waiting"
    sensor_dir = sensor_dir or os.environ.get("PAIN_SENSOR_DIR") or os.path.join(HERE, "sensors")
    if cleared(name, case["id"], sensor_dir):
        st, _ = post("/cases/%s/close" % case["id"], {"resolution": "sensor %s cleared" % name})
        if st != 200:
            return "skip"  # already closed or moved: no second good line
        _log_good(case["id"], name)
        return "closed"
    st, _ = post("/cases/%s/state" % case["id"], {"state": "diagnosing", "expect": "verifying"})
    return "diagnosing" if st == 200 else "skip"


def quiet_close(post, case, row, now=None):
    """Close a verifying case of a kind with no sensor once it is quiet (#3510).
    Returns closed, waiting (not quiet yet, or the kind has a sensor) or skip."""
    if case.get("state") != "verifying" or (row or {}).get("sensor") is not None:
        return "waiting"
    last = case.get("last_ts") or case.get("opened_at") or 0
    if (time.time() if now is None else now) - last < PAIN_QUIET_CLOSE_S:
        return "waiting"
    st, _ = post("/cases/%s/close" % case["id"],
                 {"resolution": "no repeat for %d s (quiet window), kind has no sensor" % PAIN_QUIET_CLOSE_S})
    return "closed" if st == 200 else "skip"
