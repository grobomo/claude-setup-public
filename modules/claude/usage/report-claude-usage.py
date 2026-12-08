#!/usr/bin/env python3
"""report-claude-usage.py: daily Claude Code usage, as a wiki page with a
chart, plus a one-time alert per weekly-limit level (#72; plan
wiki/plans/claude-usage.md).

Sources (all local, no network except the alert):
- Session logs ~/.claude/projects/*/**/*.jsonl: every reply carries
  message.usage (input, cache write, cache read, output tokens). Same
  message id twice (streaming copies) counts once.
- usage-limits.csv from show-claude-statusline.py: weekly % over time.

Usage: report-claude-usage.py OUT_DIR [--alert OWNER/REPO#N]
  OUT_DIR  writes usage.md and usage-chart.svg there (the wiki)
  --alert  post ONE comment when the weekly % first crosses 50, 75 or
           90 in a reset window (state file keeps what was sent)
Env: CLAUDE_PROJECTS, CLAUDE_USAGE_CSV, USAGE_ALERT_STATE, GH, TZ.
Exit: 0 ok, 1 alert post failed, 2 usage.
"""
import calendar, collections, glob, json, os, subprocess, sys, time

PROJ = os.environ.get("CLAUDE_PROJECTS", os.path.expanduser("~/.claude/projects"))
CSV = os.environ.get("CLAUDE_USAGE_CSV",
                     os.path.expanduser("~/.local/state/claude-setup/usage-limits.csv"))
STATE = os.environ.get("USAGE_ALERT_STATE",
                       os.path.expanduser("~/.local/state/claude-setup/usage-alert.json"))
LEVELS = (50, 75, 90)
DAYS = 21


def daily():
    day, seen = collections.defaultdict(collections.Counter), set()
    for f in glob.glob(os.path.join(PROJ, "**", "*.jsonl"), recursive=True):
        try:
            fh = open(f, errors="replace")
        except OSError:
            continue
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
                key = m.get("id") or (f, ts)
                if key in seen:
                    continue
                seen.add(key)
                try:
                    t = calendar.timegm(time.strptime(ts[:19], "%Y-%m-%dT%H:%M:%S"))  # UTC
                except ValueError:
                    continue
                c = day[time.strftime("%Y-%m-%d", time.localtime(t))]
                c["replies"] += 1
                for k in ("input_tokens", "cache_creation_input_tokens",
                          "cache_read_input_tokens", "output_tokens"):
                    v = u.get(k)
                    c[k] += v if isinstance(v, int) else 0
    return day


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


def page(rows, wk, last):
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
    body = (f"[claude] Usage alert: weekly limit at {wk:.0f}% (passed {hit[-1]}%).\n"
            f"Resets {when}. I slow down: routine work waits.")
    r = subprocess.run([os.environ.get("GH", "gh"), "api", f"repos/{repo}/issues/{num}/comments",
                        "-f", "body=" + body], capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        print("report-claude-usage: alert post failed", file=sys.stderr)
        return 1
    st["sent"] = hit[-1]
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    with open(STATE, "w") as f:
        json.dump(st, f)
    print(f"report-claude-usage: alert sent ({hit[-1]}%)")
    return 0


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
    day = daily()
    rows = sorted(day.items())[-DAYS:]
    wk, last = limits()
    with open(os.path.join(args[0], "usage-chart.svg"), "w") as f:
        f.write(svg(rows))
    with open(os.path.join(args[0], "usage.md"), "w") as f:
        f.write(page(rows, wk, last))
    print(f"report-claude-usage: {len(rows)} days -> {args[0]}/usage.md")
    return alert(target, last) if target else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
