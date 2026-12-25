"""Store of pain sensor readings (#3054, part of #1728).

One JSON file per sensor in PAIN_REWARDS_DIR (default /run/pain-rewards),
a directory of its own: never inside the responder state dir. A reading:
sensor, value, limit, margin, unit, checked_at.

margin is signed and always "room left": positive = healthy, zero or
negative = at or past the limit. For a floor sensor (value should stay
above limit, like free memory) margin = value - limit; for a ceiling
sensor (value should stay below limit) margin = limit - value.
"""
import json, os, tempfile, time

DEFAULT_DIR = "/run/pain-rewards"


def rewards_dir():
    return os.environ.get("PAIN_REWARDS_DIR") or DEFAULT_DIR


def margin(value, limit, floor=True):
    return value - limit if floor else limit - value


def _num(x):
    x = round(float(x), 2)
    return int(x) if x == int(x) else x


def write_reading(sensor, value, limit, unit, floor=True, checked_at=None, directory=None):
    """Store one reading atomically; returns the stored dict."""
    if not sensor or "/" in sensor or sensor.startswith("."):
        raise ValueError("bad sensor name")
    d = directory or rewards_dir()
    os.makedirs(d, exist_ok=True)
    rec = {"sensor": sensor, "value": _num(value), "limit": _num(limit),
           "margin": _num(margin(float(value), float(limit), floor)),
           "unit": unit,
           "checked_at": checked_at if checked_at is not None else int(time.time())}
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


def read_reading(sensor, directory=None):
    with open(os.path.join(directory or rewards_dir(), sensor + ".json")) as f:
        return json.load(f)
