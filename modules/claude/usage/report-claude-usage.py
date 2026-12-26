#!/usr/bin/env python3
"""report-claude-usage.py: daily Claude Code usage, as a wiki page with a
chart, plus a one-time alert per weekly-limit level (#72; plan
wiki/plans/claude-usage.md).

Sources (all local, no network except the alert):
- Session logs ~/.claude/projects/*/**/*.jsonl (or .jsonl.gz): every reply carries
  message.usage (input, cache write, cache read, output tokens). Same
  message id twice (streaming copies) counts once.
- usage-limits.csv from show-claude-statusline.py: weekly % over time.
- secretary.db (tools/secretary): when each GitHub item came in, was
  handed to Claude and closed -> the wake-up table (#78).

Usage: report-claude-usage.py OUT_DIR [--alert OWNER/REPO#N]
  OUT_DIR  writes usage.md and usage-chart.svg there (the wiki)
  --alert  post ONE comment when the weekly % first crosses 50, 75 or
           90 in a reset window (state file keeps what was sent)
Cache (#3244): USAGE_CACHE (default ~/.local/state/claude-setup/
usage-rows.json, mode 0600) keeps each log's usage rows by path, size
and mtime_ns, so a run reads only new or changed logs; deleted logs
drop out. A missing or bad cache just means a full read.
Undo: delete the file.
Env: CLAUDE_PROJECTS, CLAUDE_USAGE_CSV, SECRETARY_DB, USAGE_ALERT_STATE,
USAGE_CACHE, GH, TZ.
Exit: 0 ok, 1 alert post failed, 2 usage.
"""
import bisect, calendar, collections, glob, gzip, json, os, sqlite3, statistics, subprocess, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools"))
from atomic_write import write_atomic  # noqa: E402  (#1102)
TAG = "[L4 usage]"  # #434: own speaker tag (board tag L4 usage)

PROJ = os.environ.get("CLAUDE_PROJECTS", os.path.expanduser("~/.claude/projects"))
CSV = os.environ.get("CLAUDE_USAGE_CSV",
                     os.path.expanduser("~/.local/state/claude-setup/usage-limits.csv"))
STATE = os.environ.get("USAGE_ALERT_STATE",
                       os.path.expanduser("~/.local/state/claude-setup/usage-alert.json"))
DB = os.environ.get("SECRETARY_DB",
                    os.path.expanduser("~/.local/state/claude-setup/secretary.db"))
CACHE = os.environ.get("USAGE_CACHE",
                       os.path.expanduser("~/.local/state/claude-setup/usage-rows.json"))
LEVELS = (50, 75, 90)
DAYS = 21


KEYS = ("input_tokens", "cache_creation_input_tokens",
        "cache_read_input_tokens", "output_tokens")


def _read_rows(f):
    """Usage rows of one log: [id or None, timestamp, 4 counts]; None
    if it cannot be opened."""
    try:
        fh = (gzip.open(f, "rt", errors="replace") if f.endswith(".gz")
              else open(f, errors="replace"))
    except OSError:
        return None
    rows = []
    with fh:
        for line in fh:
            if '"usage"' not in line:
                continue
            try:
                d = json.loads(line)
            except ValueError:
                continue
            m = d.get("message") if isinstance(d, dict) else None
            u = m.get("usage") if isinstance(m, dict) else None
            ts = d.get("timestamp")
            if not isinstance(u, dict) or not isinstance(ts, str):
                continue
            rows.append([m.get("id") or None, ts] + [
                u.get(k) if isinstance(u.get(k), int) else 0 for k in KEYS])
    return rows


def _load_cache():
    """{path: {"size", "mtime_ns", "rows"}}; anything wrong -> {} (#3244)."""
    try:
        with open(CACHE) as fh:
            c = json.load(fh)
    except (OSError, ValueError):
        return {}
    return c if isinstance(c, dict) else {}


def daily():
    """Returns ({day: Counter}, [(utc_epoch, cache_read)] per reply)."""
    day, seen, reps = collections.defaultdict(collections.Counter), set(), []
    # *.jsonl.gz: old transcripts gzipped by clean-claude-scratch (#1045)
    files = [f for ext in ("*.jsonl", "*.jsonl.gz") for f in glob.glob(
        os.path.join(PROJ, "**", ext), recursive=True)]
    old, new, changed = _load_cache(), {}, False
    for f in files:
        try:
            st = os.stat(f)
        except OSError:
            continue
        e = old.get(f)
        if (isinstance(e, dict) and e.get("size") == st.st_size
                and e.get("mtime_ns") == st.st_mtime_ns
                and isinstance(e.get("rows"), list)):
            rows = e["rows"]
        else:
            rows, changed = _read_rows(f), True
            if rows is None:
                continue
        new[f] = {"size": st.st_size, "mtime_ns": st.st_mtime_ns, "rows": rows}
        for r in rows:
            if not (isinstance(r, list) and len(r) == 6 and isinstance(r[1], str)):
                continue
            mid, ts = r[0], r[1]
            key = mid if mid is not None else (f, ts)
            try:
                if key in seen:
                    continue
                seen.add(key)
            except TypeError:  # id that is not hashable (bad cache)
                continue
            try:
                t = calendar.timegm(time.strptime(ts[:19], "%Y-%m-%dT%H:%M:%S"))  # UTC
            except ValueError:
                continue
            cr = r[4] if isinstance(r[4], int) else 0
            reps.append((t, cr))
            c = day[time.strftime("%Y-%m-%d", time.localtime(t))]
            c["replies"] += 1
            for k, v in zip(KEYS, r[2:]):
                c[k] += v if isinstance(v, int) else 0
    if changed or set(new) != set(old):
        try:
            os.makedirs(os.path.dirname(os.path.abspath(CACHE)), exist_ok=True)
            write_atomic(CACHE, json.dumps(new), mode=0o600)
        except OSError as ex:
            print("usage cache not saved: %s" % ex, file=sys.stderr)
    return day, reps


def _utc(s):
    try:
        return calendar.timegm(time.strptime(s[:19], "%Y-%m-%dT%H:%M:%S"))
    except (TypeError, ValueError):
        return None


def wakes(reps):
    """One wake-up = one hand-over (items batched into it have no
    given_at and are closed at its given_at). Per local day: count,
    median wait (oldest item in -> handed over, min), median k tokens
    read from hand-over to close. {} if there is no queue database.
    Reads use a prefix sum over replies sorted by time: bisect_left on
    the hand-over and bisect_right on the close, so a reply exactly at
    either end counts (as g_t <= t <= end did), in O(log n) per item."""
    if not os.path.exists(DB):
        return {}
    try:
        con = sqlite3.connect(f"file:{DB}?mode=ro", uri=True)
        items = con.execute("select created, given_at, closed_at from items").fetchall()
        con.close()
    except sqlite3.Error:
        return {}
    joined = collections.defaultdict(list)          # closed_at -> created of batched
    for cr, g, cl in items:
        if not g and cl:
            joined[cl].append(cr)
    reps = sorted(reps)
    times = [t for t, _ in reps]
    prefix = [0]
    for _, r in reps:
        prefix.append(prefix[-1] + r)
    out = collections.defaultdict(lambda: ([], []))
    for cr, g, cl in items:
        g_t, end = _utc(g), _utc(cl)
        if g_t is None or end is None:
            continue
        old = [x for x in (_utc(c) for c in [cr] + joined.get(g, [])) if x is not None]
        wait = (g_t - min(old)) / 60 if old else 0
        read = prefix[bisect.bisect_right(times, end)] - prefix[bisect.bisect_left(times, g_t)]
        w, k = out[time.strftime("%Y-%m-%d", time.localtime(g_t))]
        w.append(wait); k.append(read / 1000)
    return {d: (len(w), statistics.median(w), statistics.median(k))
            for d, (w, k) in out.items()}


def limits():
    """{day: max weekly %}, and the latest (epoch, weekly %, resets_at)."""
    out, last = {}, None
    try:
        rows = open(CSV).read().split()
    except OSError:
        return out, last
    for r in rows:
        p = r.split(",")
        if len(p) < 4 or not p[2]:
            continue
        try:
            t, wk = int(p[0]), float(p[2])
        except ValueError:
            continue
        k = time.strftime("%Y-%m-%d", time.localtime(t))
        out[k] = max(out.get(k, 0), wk)
        last = (t, wk, p[3])
    return out, last


def svg(rows):
    """Bars: tokens read (millions) per day. Phone width, no script."""
    w, h, pad = 360, 180, 28
    vals = [r[1]["cache_read_input_tokens"] / 1e6 for r in rows]
    top = max(vals + [1])
    bw = (w - pad - 4) / max(1, len(rows))
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h + 30}" '
             f'viewBox="0 0 {w} {h + 30}" font-family="sans-serif" font-size="10">',
             f'<text x="{pad}" y="12">Tokens read per day (millions)</text>',
             f'<line x1="{pad}" y1="{h}" x2="{w}" y2="{h}" stroke="#a2a9b1"/>',
             f'<text x="0" y="24">{top:.0f}</text><text x="0" y="{h}">0</text>']
    for i, ((d, _), v) in enumerate(zip(rows, vals)):
        bh = (h - 24) * v / top
        x = pad + i * bw
        parts.append(f'<rect x="{x + 1:.1f}" y="{h - bh:.1f}" width="{bw - 2:.1f}" '
                     f'height="{bh:.1f}" fill="#3366cc"/>')
        if i % max(1, len(rows) // 6) == 0:
            parts.append(f'<text x="{x:.1f}" y="{h + 14}">{d[5:]}</text>')
    parts.append("</svg>")
    return "\n".join(parts) + "\n"


def page(rows, wk, last, wake=None):
    now = time.strftime("%Y-%m-%d %H:%M %Z")
    out = ["# Claude usage", "",
           f"Generated {now} by modules/claude/usage/report-claude-usage.py (#72).",
           "Read = the session re-read on every reply (cache reads); it is",
           "the main cost driver; k/rep = average context size (k tokens) (the number\nto watch when testing a smaller context, #72). Week % = highest\nweekly limit seen that day.", "",
           "![Tokens read per day](usage-chart.svg)", "",
           "| Day | Reply | Read M | k/rep | Wk% |",
           "|---|---|---|---|---|"]
    for d, c in reversed(rows):
        w = f"{wk[d]:.0f}" if d in wk else ""
        per = c['cache_read_input_tokens'] // 1000 // max(1, c['replies'])
        out.append(f"| {d[5:]} | {c['replies']} | "
                   f"{c['cache_read_input_tokens'] / 1e6:.0f} | {per} | {w} |")
    if wake:
        out += ["", "## Hand-overs (#78)", "",
                "Each = GitHub item(s) given to",
                "Claude in one go. Wait = minutes",
                "from comment to hand-over; k/hand",
                "= k tokens read until closed",
                "(medians).", "",
                "| Day | Hand | Wait | k/hand |", "|---|---|---|---|"]
        for d in sorted(wake, reverse=True)[:DAYS]:
            n, w, k = wake[d]
            out.append(f"| {d[5:]} | {n} | {w:.0f} | {k:.0f} |")
    if last:
        out += ["", f"Weekly limit now: {last[1]:.0f}% (as of "
                f"{time.strftime('%m-%d %H:%M', time.localtime(last[0]))}); resets "
                + (time.strftime("%a %H:%M %Z", time.localtime(int(last[2]))) if last[2].isdigit() else "?") + "."]
    return "\n".join(out) + "\n"


def alert(target, last):
    """Comment once per level per reset window. Returns exit code."""
    if not last:
        return 0
    _, wk, resets = last
    hit = [lv for lv in LEVELS if wk >= lv]
    if not hit:
        return 0
    try:
        st = json.load(open(STATE))
    except (OSError, ValueError):
        st = {}
    if st.get("resets_at") != resets:
        st = {"resets_at": resets, "sent": 0}
    if hit[-1] <= st.get("sent", 0):
        return 0
    repo, _, num = target.partition("#")
    when = time.strftime("%a %H:%M %Z", time.localtime(int(resets))) if resets.isdigit() else "?"
    body = (f"{TAG} Usage alert: weekly limit at {wk:.0f}% (passed {hit[-1]}%).\n"
            f"Resets {when}. I slow down: routine work waits.")
    r = subprocess.run([os.environ.get("GH", "gh"), "api", f"repos/{repo}/issues/{num}/comments",
                        "-f", "body=" + body], capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        print("report-claude-usage: alert post failed", file=sys.stderr)
        return 1
    st["sent"] = hit[-1]
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    write_atomic(STATE, json.dumps(st))
    print(f"report-claude-usage: alert sent ({hit[-1]}%)")
    return 0


def subagent_section():
    """Which model each subagent ran on, flags on Opus (#246)."""
    tool = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                        "..", "..", "..", "tools", "report-subagent-models")
    try:
        r = subprocess.run([sys.executable, "-I", tool, PROJ],
                           capture_output=True, text=True, timeout=60)
        txt = (r.stdout + r.stderr).strip()
    except (OSError, subprocess.TimeoutExpired) as e:
        txt = f"report-subagent-models failed: {e}"
    return "\n## Subagent models (#246)\n\n" + "\n".join(
        "    " + ln for ln in txt.splitlines()) + "\n"


def main(argv):
    args = list(argv)
    target = ""
    if "--alert" in args:
        i = args.index("--alert")
        target = args[i + 1] if i + 1 < len(args) else ""
        del args[i:i + 2]
        if "#" not in target or not target.split("#")[1].isdigit():
            print(__doc__.split("\n\n")[2], file=sys.stderr)
            return 2
    if len(args) != 1 or not os.path.isdir(args[0]):
        print(__doc__.split("\n\n")[2], file=sys.stderr)
        return 2
    day, reps = daily()
    rows = sorted(day.items())[-DAYS:]
    wk, last = limits()
    with open(os.path.join(args[0], "usage-chart.svg"), "w") as f:  # plain-write: page rebuilt every run
        f.write(svg(rows))
    with open(os.path.join(args[0], "usage.md"), "w") as f:  # plain-write: page rebuilt every run
        f.write(page(rows, wk, last, wakes(reps)) + subagent_section())
    print(f"report-claude-usage: {len(rows)} days -> {args[0]}/usage.md")
    return alert(target, last) if target else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
