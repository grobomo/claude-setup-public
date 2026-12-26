"""Store of pain sensor readings (#3054, part of #1728).

One JSON file per sensor in PAIN_REWARDS_DIR when set, else
$XDG_STATE_HOME (default ~/.local/state)/claude-setup/pain-readings,
mode 0700 (decision 0227). /run/pain-rewards belongs to the scorer
alone (0222); the main user never writes it. Never inside the
responder state dir. A reading:
sensor, value, limit, margin, unit, checked_at.

margin is signed and always "room left": positive = healthy, zero or
negative = at or past the limit. For a floor sensor (value should stay
above limit, like free memory) margin = value - limit; for a ceiling
sensor (value should stay below limit) margin = limit - value.

Verdict-only reading (#3114): a sensor with no limit (bad-post,
producer-heartbeat, state-mismatch) stores value, limit, margin and unit
null plus verdict "clean" or "pain"; verdict null = stale or bad input.
clean_runs counts clean runs in a row and drops to 0 on pain or stale.
detail (#3341): for pain, the sensor's first 5 stdout lines (the hits), else null.
"""
import json, os, tempfile, time

DEFAULT_SUBDIR = "claude-setup/pain-readings"
STALE_SECS = 900


def rewards_dir():
    env = os.environ.get("PAIN_REWARDS_DIR")
    if env:
        return env
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(
        os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, DEFAULT_SUBDIR)


def _make_dir(directory):
    """Resolve and create the readings dir; return it.
    Explicit directory or PAIN_REWARDS_DIR: plain makedirs.
    Default state dir: mode 0700 (makedirs mode + chmod)."""
    d = directory or rewards_dir()
    if directory or os.environ.get("PAIN_REWARDS_DIR"):
        os.makedirs(d, exist_ok=True)
    else:
        os.makedirs(d, mode=0o700, exist_ok=True)
        os.chmod(d, 0o700)
    return d


def margin(value, limit, floor=True):
    return value - limit if floor else limit - value


def _num(x):
    x = round(float(x), 2)
    return int(x) if x == int(x) else x


def _check_name(sensor):
    if not sensor or "/" in sensor or sensor.startswith("."):
        raise ValueError("bad sensor name")


def _streak(prev, pain, stale, when):
    """(clean_runs, last_pain_at) after this run."""
    last_pain = prev.get("last_pain_at")
    if pain and not stale:
        return 0, when
    if stale or not isinstance(prev.get("clean_runs"), int):
        return (0 if stale else 1), last_pain
    return prev["clean_runs"] + 1, last_pain


def _store(d, sensor, rec):
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".tmp-")
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(rec, f, sort_keys=True)
            f.write("\n")
        os.replace(tmp, os.path.join(d, sensor + ".json"))
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise
    return rec


def _prev(sensor, d):
    try:
        return read_reading(sensor, d)
    except (OSError, ValueError):
        return {}


def write_verdict(sensor, verdict, checked_at=None, directory=None, now=None, detail=None):
    """Store a verdict-only reading: verdict "clean", "pain" or None (stale).
    detail (#3341): the sensor's first lines of stdout, kept only for pain."""
    _check_name(sensor)
    if verdict not in ("clean", "pain", None):
        raise ValueError("bad verdict")
    d = _make_dir(directory)
    when = checked_at if checked_at is not None else int(time.time())
    now = now if now is not None else int(time.time())
    stale = verdict is None or now - when > STALE_SECS
    runs, last_pain = _streak(_prev(sensor, d), verdict == "pain", stale, when)
    rec = {"sensor": sensor, "value": None, "limit": None, "margin": None, "unit": None,
           "verdict": None if stale else verdict,
           "checked_at": when, "clean_runs": runs, "last_pain_at": last_pain,
           "detail": detail if verdict == "pain" and not stale else None}
    return _store(d, sensor, rec)


def write_reading(sensor, value, limit, unit, floor=True, checked_at=None, directory=None,
                  stale=False, now=None):
    """Store one reading atomically; returns the stored dict."""
    _check_name(sensor)
    d = _make_dir(directory)
    when = checked_at if checked_at is not None else int(time.time())
    now = now if now is not None else int(time.time())
    stale = bool(stale) or now - when > STALE_SECS
    m = margin(float(value), float(limit), floor)
    runs, last_pain = _streak(_prev(sensor, d), m <= 0, stale, when)
    rec = {"sensor": sensor, "value": _num(value), "limit": _num(limit),
           "margin": _num(margin(float(value), float(limit), floor)),
           "unit": unit,
           "checked_at": when, "clean_runs": runs, "last_pain_at": last_pain}
    return _store(d, sensor, rec)


def read_reading(sensor, directory=None):
    with open(os.path.join(directory or rewards_dir(), sensor + ".json")) as f:
        return json.load(f)
