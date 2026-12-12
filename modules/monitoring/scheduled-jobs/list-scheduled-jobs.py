#!/usr/bin/python3 -I
"""List every scheduled job (systemd timers), grouped by period.

Reads `systemctl [--user] list-timers --all -o json` and one
`systemctl show` per scope for periods and results. Failed jobs
come first. Output fits 38 columns (phone).

Usage: list-scheduled-jobs.py [--json] [--check-repo DIR]
  --json        machine output (for the app's Schedule page)
  --check-repo  also list repo *.timer files not installed
Env: SYSTEMCTL (default systemctl).
Exit 0 ok, 1 a repo timer is missing, 2 error.
Plan: wiki/plans/schedule-view.md (#193)
"""
import datetime, glob, json, os, re, subprocess, sys

SYSTEMCTL = os.environ.get("SYSTEMCTL", "systemctl")
UNITS = {"s": 1, "sec": 1, "min": 60, "h": 3600, "d": 86400,
         "w": 604800}
DAYS = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")


def sctl(scope, *args):
    cmd = [SYSTEMCTL] + (["--user"] if scope == "user" else [])
    r = subprocess.run(cmd + list(args), capture_output=True,
                       text=True, stdin=subprocess.DEVNULL,
                       timeout=60)
    if r.returncode:
        raise RuntimeError(" ".join(args[:1]) + ": "
                           + r.stderr.strip()[:200])
    return r.stdout


def blocks(text):
    """`systemctl show` output -> {Id: {key: value}}."""
    out = {}
    for b in text.split("\n\n"):
        d = {}
        for l in b.splitlines():
            if "=" in l:  # Timers* keys repeat: join them
                k, v = l.split("=", 1)
                d[k] = d[k] + " " + v if k in d else v
        if "Id" in d:
            out[d["Id"]] = d
    return out


def seconds(span):
    """'1d 2h', '2min' -> seconds (None if not parsable)."""
    parts = re.findall(r"(\d+)\s*([a-z]+)", span)
    if not parts or any(u not in UNITS for _, u in parts):
        return None
    return sum(int(n) * UNITS[u] for n, u in parts)


def period(timer):
    """show block of a timer -> (label, sort seconds)."""
    cal = re.search(r"OnCalendar=([^;]+?) ;",
                    timer.get("TimersCalendar", ""))
    if cal:
        c = cal.group(1).strip()
        m = re.fullmatch(r"(?:(\w{3}) )?\*-\*-\* "
                         r"(\*|\d+):(\d+):\d+", c)
        if m and m.group(2) != "*":
            hm = f"{m.group(2)}:{m.group(3)}"
            if m.group(1) in DAYS:
                return f"weekly {m.group(1)} {hm}", 604800
            if not m.group(1):
                return f"daily {hm}", 86400
        if m and not m.group(1):
            return f"hourly at :{m.group(3)}", 3600
        m = re.fullmatch(r"\*-\*-\* (\*|\d+/\d+|\d+):"
                         r"(\*|\d+/\d+|\d+):\d+", c)
        if m:
            h, mi = m.groups()
            if h == "*" and mi == "*":
                return "every 1min", 60
            if h == "*" and "/" in mi:
                n = int(mi.split("/")[1])
                return f"every {n}min", n * 60
            if "/" in h and mi.isdigit():
                n = int(h.split("/")[1])
                return f"every {n}h", n * 3600
        return "at " + c, 10**9
    mono = re.findall(r"(On\w+)USec=([^;]+?) ;",
                      timer.get("TimersMonotonic", ""))
    rep = [v for k, v in mono if k in ("OnUnitActive",
                                       "OnUnitInactive")]
    if rep:
        return "every " + rep[0].strip(), seconds(rep[0]) or 10**9
    if mono:
        return "once after " + mono[0][1].strip(), 10**9 + 1
    return "unknown", 10**9 + 2


def when(us):
    if not us:
        return "-"
    t = datetime.datetime.fromtimestamp(us / 1e6)
    return f"{t:%a %H:%M}"


def why(svc, name):
    """#225: the service's Description=, the reason the job runs.
    systemd falls back to the unit name: that says nothing, so ""."""
    d = svc.get("Description", "")
    return "" if d in (name, name[:-len(".service")]) else d


def collect():
    jobs = []
    for scope in ("user", "system"):
        timers = json.loads(sctl(scope, "list-timers", "--all",
                                 "-o", "json") or "[]")
        if not timers:
            continue
        props = ["-p", "Id,TimersCalendar,TimersMonotonic,"
                 "Result,ActiveState,Description"]
        names = [t["unit"] for t in timers] + \
                [t["activates"] for t in timers]
        info = blocks(sctl(scope, "show", *props, *names))
        for t in timers:
            label, secs = period(info.get(t["unit"], {}))
            svc = info.get(t["activates"], {})
            failed = (svc.get("ActiveState") == "failed" or
                      svc.get("Result", "success") != "success")
            jobs.append({"job": t["unit"][:-len(".timer")],
                         "scope": scope, "period": label,
                         "secs": secs, "last": t.get("last") or 0,
                         "next": t.get("next") or 0,
                         "result": svc.get("Result", "?"),
                         "failed": failed,
                         "why": why(svc, t["activates"])})
    jobs.sort(key=lambda j: (not j["failed"], j["secs"],
                             j["period"], j["job"]))
    return jobs


def missing(jobs, root):
    """Repo *.timer files not installed. Also sets each user job's
    module: the folder of its .timer file, else of the first *.sh
    (install-*.sh first) naming the job and '.timer' (heredoc)."""
    where = {os.path.basename(f)[:-6]:
             os.path.relpath(os.path.dirname(f), root)
             for f in glob.glob(os.path.join(root, "**", "*.timer"),
                                recursive=True)}
    scripts = []
    for f in sorted(glob.glob(os.path.join(root, "**", "*.sh"),
                              recursive=True),  # installers first
                    key=lambda f: (not os.path.basename(f)
                                   .startswith("install-"), f)):
        if "/tests/" in f:
            continue
        with open(f, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        if ".timer" in text:
            scripts.append((os.path.relpath(os.path.dirname(f),
                                            root), text))
    for j in jobs:
        j["module"] = None
        if j["scope"] != "user":
            continue
        j["module"] = where.get(j["job"]) or next(
            (d for d, t in scripts
             if re.search(r"(?<![\w-])" + re.escape(j["job"])
                          + r"(?![\w-])", t)), None)
    have = {j["job"] for j in jobs}
    return sorted(set(where) - have)


def render(jobs, miss):
    lines, group = [], None
    for j in jobs:
        g = "FAILED" if j["failed"] else j["period"]
        if g != group:
            lines.append(("" if group is None else "\n") + g)
            group = g
        name = j["job"] + (" (sys)" if j["scope"] == "system" else "")
        res = j["result"] if j["failed"] else "ok"
        lines.append(f"  {name[:28]:28} {res[:7]}")
        lines.append(f"    last {when(j['last']):9}  "
                     f"next {when(j['next'])}")
    if miss:
        lines.append("\nIN REPO, NOT INSTALLED")
        lines += [f"  {m[:34]}" for m in miss]
    return "\n".join(lines)


def main(argv):
    args = list(argv)
    as_json = "--json" in args
    if as_json:
        args.remove("--json")
    root = None
    if args[:1] == ["--check-repo"] and len(args) == 2:
        root, args = args[1], []
    if args:
        print(next(x for x in __doc__.splitlines()
                   if x.startswith("Usage")), file=sys.stderr)
        return 2
    try:
        jobs = collect()
    except (RuntimeError, OSError, ValueError,
            subprocess.SubprocessError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    miss = missing(jobs, root) if root else []
    if as_json:
        print(json.dumps({"jobs": jobs, "missing": miss}))
    else:
        print(render(jobs, miss))
    return 1 if miss else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
