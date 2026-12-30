#!/usr/bin/python3 -I
"""Friction trend (#2230, part of #1728): daily history and rising trends.

Usage:
  friction_trend.py record [--history F] [--user U] [--day D]
      Run tools/count-transcript-friction --json --hours 24 (env
      FRICTION_COUNTER) and write one line for the day into F (default
      ~/.local/state/claude-setup/friction/history.jsonl, mode 640, its
      folder 750). A second run on the same day replaces that day's line.
      A line holds numbers and the counter's 60-character block reasons.
  friction_trend.py check [--today D] [--state F] [--post] [HISTORY...]
      Compare the last 7 days with the 7 before, per user and per block
      reason (decision 0073). A rise of 50% or more AND at least 5 more
      counts makes one item per user, naming the top 3 reasons. Under 14
      days of history nothing is flagged. --post files each item with
      `secretary add-local alert` (env SECRETARY), at most one per user
      per 7 days (kept in --state). Without --post it prints them.
  friction_trend.py text [--today D] [HISTORY...]
      The week-over-week numbers as plain text (input of the weekly stage).
With no HISTORY files: env FRICTION_HISTORIES (space separated: the other
users' group-readable files), else the local one.
Exit 0 ok, 2 bad args.
"""
import collections, datetime, json, os, pwd, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
sys.path.insert(0, os.path.join(ROOT, "tools"))
from atomic_write import write_atomic  # noqa: E402
STATE = os.path.expanduser("~/.local/state/claude-setup")
HISTORY = os.path.join(STATE, "friction", "history.jsonl")
MIN_DAYS, WINDOW, RISE, MORE, REPEAT_DAYS = 14, 7, 0.5, 5, 7


def day_of(s):
    return datetime.date.fromisoformat(s)


def read_history(path):
    """Lines of PATH as dicts, newest line per (user, day); bad lines skipped."""
    seen = {}
    try:
        f = open(path, encoding="utf-8", errors="replace")
    except OSError:
        return []
    with f:
        for line in f:
            try:
                r = json.loads(line)
                day_of(r["day"])
                r["user"], int(r["blocks"])
            except (ValueError, KeyError, TypeError):
                continue
            seen[(r["user"], r["day"])] = r
    return list(seen.values())


def window_sums(recs, end):
    """(last, prev) -> (blocks total, Counter per reason) for the 7 days
    ending END and the 7 before."""
    out = []
    for lo, hi in ((0, WINDOW - 1), (WINDOW, 2 * WINDOW - 1)):
        n, why = 0, collections.Counter()
        for r in recs:
            age = (end - day_of(r["day"])).days
            if lo <= age <= hi:
                n += int(r["blocks"])
                for c, t in r.get("reasons") or []:
                    why[t] += int(c)
        out.append((n, why))
    return out


def rises(last, prev):
    return last - prev >= MORE and last >= prev * (1 + RISE)


def trend_user(recs, today):
    """None, or a dict (user numbers) when the user's trend is rising."""
    days = {r["day"] for r in recs}
    if len(days) < MIN_DAYS:
        return None
    end = min(today, max(day_of(d) for d in days))
    (n1, w1), (n0, w0) = window_sums(recs, end)
    top = sorted(((w1[t] - w0[t], t) for t in w1 if w1[t] > w0[t]),
                 reverse=True)[:3]
    hit = rises(n1, n0) or any(rises(w1[t], w0[t]) for t in w1)
    return {"last": n1, "prev": n0, "top": top, "hit": hit}


def by_user(paths):
    users = collections.defaultdict(list)
    for p in paths:
        for r in read_history(p):
            users[r["user"]].append(r)
    return users


def items(paths, today):
    out = []
    for u, recs in sorted(by_user(paths).items()):
        t = trend_user(recs, today)
        if t and t["hit"]:
            why = "; ".join("%s: +%d" % (r, n) for n, r in t["top"]) \
                or "(no single reason)"
            out.append((u, "friction rising for %s: %d blocks in 7 days, "
                        "%d before" % (u, t["last"], t["prev"]),
                        "Blocks by hooks and gates in the last 7 days: %d; "
                        "the 7 days before: %d.\nTop reasons (rise): %s\n"
                        "Decide a fix as usual: a card and, if it changes "
                        "how things work, a decision record (#2230)."
                        % (t["last"], t["prev"], why)))
    return out


def text(paths, today):
    lines = []
    for u, recs in sorted(by_user(paths).items()):
        t = trend_user(recs, today)
        if not t:
            lines.append("%s: under %d days of history, no trend" % (u, MIN_DAYS))
            continue
        lines.append("%s: last 7 days %d blocks, before %d%s" % (
            u, t["last"], t["prev"], " (RISING)" if t["hit"] else ""))
        lines += ["  %s: +%d" % (r, n) for n, r in t["top"]]
    return "\n".join(lines) or "no friction history"


def record(history, user, day):
    cmd = os.environ.get("FRICTION_COUNTER") or os.path.join(
        ROOT, "tools", "count-transcript-friction")
    r = subprocess.run([cmd, "--json", "--hours", "24"], capture_output=True,
                       text=True, timeout=300)
    tot = None
    for line in r.stdout.splitlines():
        try:
            d = json.loads(line)
        except ValueError:
            continue
        if isinstance(d, dict) and d.get("session") == "TOTAL":
            tot = d
    if r.returncode or tot is None:
        print("error: counter gave no TOTAL line", file=sys.stderr)
        return 2
    new = {"day": day, "user": user, "blocks": tot["blocks"],
           "errors": tot["errors"], "streaks": tot["streaks"],
           "reasons": tot["reasons"]}
    old = [r for r in read_history(history)
           if not (r["user"] == user and r["day"] == day)]
    d = os.path.dirname(history)
    os.makedirs(d, exist_ok=True)
    os.chmod(d, 0o750)
    tmp = history + ".tmp"
    with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o640), "w") as f:
        for r in old + [new]:
            f.write(json.dumps(r, sort_keys=True) + "\n")
    os.chmod(tmp, 0o640)
    os.replace(tmp, history)
    print(json.dumps(new, sort_keys=True))
    return 0


def post(its, state, today):
    try:
        seen = json.load(open(state))
    except (OSError, ValueError):
        seen = {}
    sec = os.environ.get("SECRETARY") or os.path.join(ROOT, "tools", "secretary")
    for u, title, body in its:
        last = seen.get(u)
        if last and (today - day_of(last)).days < REPEAT_DAYS:
            print("skip %s: flagged on %s" % (u, last))
            continue
        r = subprocess.run([sec, "add-local", "alert", title[:200], body],
                           capture_output=True, text=True, timeout=60)
        if r.returncode:
            print("error: secretary: " + r.stderr.strip()[-200:], file=sys.stderr)
            continue
        seen[u] = today.isoformat()
        print("filed: " + title)
    os.makedirs(os.path.dirname(os.path.abspath(state)), exist_ok=True)
    write_atomic(state, json.dumps(seen))


def main(argv):
    a = list(argv)

    def opt(name, default):
        if name in a:
            i = a.index(name)
            v = a[i + 1] if i + 1 < len(a) else None
            del a[i:i + 2]
            return v
        return default
    cmd = a.pop(0) if a else ""
    if cmd == "record":
        h = opt("--history", HISTORY)
        u = opt("--user", pwd.getpwuid(os.getuid()).pw_name)
        d = opt("--day", datetime.date.today().isoformat())
        return record(h, u, d) if not a and h and u and d else 2
    if cmd in ("check", "text"):
        today = opt("--today", datetime.date.today().isoformat())
        state = opt("--state", os.path.join(STATE, "friction", "flagged.json"))
        do_post = "--post" in a
        if do_post:
            a.remove("--post")
        try:
            today = day_of(today)
        except (ValueError, TypeError):
            return 2
        a = a or (os.environ.get("FRICTION_HISTORIES") or HISTORY).split()
        if cmd == "text":
            print(text(a, today))
            return 0
        its = items(a, today)
        if do_post:
            post(its, state, today)
        else:
            for _, t, b in its:
                print(t + "\n" + b)
        return 0
    print(__doc__.split("\n\n")[0], file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
