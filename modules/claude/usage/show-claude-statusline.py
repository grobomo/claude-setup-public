#!/usr/bin/env python3
"""show-claude-statusline.py: Claude Code status line that also logs
usage limits (#72, plan in wiki/plans/claude-usage.md).

Claude Code runs this after replies and pipes a JSON object on stdin
(code.claude.com/docs/en/statusline). We print one short line:
    Opus 5.5 | 5h 23% | week 41% | high
The last part is the effort level (#2773: the level only, no word,
to keep the line short); it comes from effort.level; Claude Code leaves it
out when the model has no effort setting, and then so do we.
and append the limits to a CSV, at most once per 10 minutes:
    epoch,five_hour_pct,seven_day_pct,seven_day_resets_at
rate_limits exists only for claude.ai subscribers and only after the
first reply; missing values are printed as "?" and logged empty.
Config: CLAUDE_USAGE_CSV (default ~/.local/state/claude-setup/usage-limits.csv).
Never fails: a status line must not break the session.
"""
import json, os, sys, time

CSV = os.environ.get("CLAUDE_USAGE_CSV",
                     os.path.expanduser("~/.local/state/claude-setup/usage-limits.csv"))
EVERY = 600


def pct(win):
    v = win.get("used_percentage") if isinstance(win, dict) else None
    return float(v) if isinstance(v, (int, float)) else None


def save_effort(level):
    """#2796: STATE_DIR/status/NAME.effort = {"time","level"}, atomic, for
    the todo app's status block (same NAME as record-claude-status.py)."""
    try:
        import getpass
        name = os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser()
        d = os.path.join(os.environ.get("STATE_DIR") or os.path.expanduser(
            "~/.local/state/claude-setup"), "status")
        os.makedirs(d, mode=0o700, exist_ok=True)
        p = os.path.join(d, name + ".effort")
        with open(p + ".tmp", "w", encoding="utf-8") as f:
            json.dump({"time": time.time(), "level": level}, f)
        os.replace(p + ".tmp", p)
    except (OSError, KeyError):
        pass


def p0_part():
    """#4497: " | P0 KEY" (the open P0 support key) or " | P0 none" when a P0
    signal is over its threshold; empty when calm or on any error."""
    try:
        import subprocess
        p = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                         "..", "continuous-work", "p0-support.py")
        k = subprocess.run([sys.executable, "-I", p, "--key"], capture_output=True,
                           text=True, timeout=3).stdout.strip()
        return " | P0 " + k[:40] if k else ""
    except Exception:
        return ""


def main():
    try:
        d = json.load(sys.stdin)
    except ValueError:
        d = {}
    model = (d.get("model") or {}).get("display_name") or "Claude"
    rl = d.get("rate_limits") or {}
    h5, wk = pct(rl.get("five_hour")), pct(rl.get("seven_day"))
    show = lambda v: "?" if v is None else f"{v:.0f}%"
    e = d.get("effort")
    eff = e.get("level") if isinstance(e, dict) else None
    eff_part = f" | {eff}" if isinstance(eff, str) and eff else ""
    print(f"{model} | 5h {show(h5)} | week {show(wk)}{eff_part}{p0_part()}")
    if isinstance(eff, str) and eff:
        save_effort(eff)
    if h5 is None and wk is None:
        return
    try:
        now = int(time.time())
        last = 0
        if os.path.exists(CSV):
            with open(CSV, "rb") as f:
                f.seek(max(0, os.path.getsize(CSV) - 200))
                tail = f.read().decode(errors="replace").strip().splitlines()
            if tail:
                last = int(tail[-1].split(",")[0] or 0)
        if now - last < EVERY:
            return
        os.makedirs(os.path.dirname(CSV), exist_ok=True)
        resets = (rl.get("seven_day") or {}).get("resets_at", "")
        with open(CSV, "a") as f:
            f.write(f"{now},{'' if h5 is None else h5},{'' if wk is None else wk},{resets}\n")
    except (OSError, ValueError):
        pass


if __name__ == "__main__":
    main()
