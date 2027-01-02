#!/usr/bin/python3 -I
"""collect-user-words (#4994, dl-e5a8c0dc): every text the user wrote
in the last N days, one JSON row per text: id, source, time, text.

Usage: collect-user-words.py [--days N] [--repos A/B,C/D]
Sources (STATE = $STATE_DIR or ~/.local/state/claude-setup):
- STATE/direct-chats.jsonl, STATE/receptionist-chats.jsonl (at, q);
- issue and PR comments by the user on --repos (default: $BOARD_REPO
  and $PUBLIC_REPO); the login is $ROUTE_OWNER (config). Unset: no
  comments, said on stderr. Never hard-coded;
- STATE/user-sentiment.jsonl rows with score "pain" (the correction
  rows of tools/score-user-messages; only the short quote is kept).
Dropped: quoted lines (start with >), fenced blocks, bot and manager
comments (other login), empty rest. Exit 0.
Plan: wiki/plans/daily-reflection.md (user themes)
"""
import datetime, json, os, re, subprocess, sys


def state_dir():
    return (os.environ.get("STATE_DIR")
            or os.path.expanduser("~/.local/state/claude-setup"))


def clean(text):
    """Text minus quoted lines and fenced blocks; "" if nothing is left."""
    out, fenced = [], False
    for line in str(text).splitlines():
        if line.lstrip().startswith("```"):
            fenced = not fenced
            continue
        if fenced or line.lstrip().startswith(">"):
            continue
        out.append(line.rstrip())
    return "\n".join(out).strip()


def parse_time(s):
    try:
        t = datetime.datetime.fromisoformat(str(s).replace("Z", "+00:00"))
    except ValueError:
        return None
    if t.tzinfo:
        t = t.astimezone().replace(tzinfo=None)
    return t


def jsonl(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    d = json.loads(line)
                except ValueError:
                    continue
                if isinstance(d, dict):
                    yield d
    except OSError:
        return


def chat_rows(state, since):
    for name in ("direct-chats.jsonl", "receptionist-chats.jsonl"):
        for d in jsonl(os.path.join(state, name)):
            t = parse_time(d.get("at"))
            text = clean(d.get("q")) if isinstance(d.get("q"), str) else ""
            if t and t >= since and text:
                yield {"source": name.split(".")[0], "time": str(d["at"]),
                       "text": text, "_t": t}


def pain_rows(state, since):
    for d in jsonl(os.path.join(state, "user-sentiment.jsonl")):
        t = parse_time(d.get("time"))
        text = clean(d.get("quote") or "")
        if d.get("score") == "pain" and t and t >= since and text:
            yield {"source": "correction:" + str(d.get("source", "")),
                   "time": str(d["time"]), "text": text, "_t": t}


def comment_rows(repos, login, since, runner=None):
    runner = runner or (lambda c: subprocess.run(
        c, capture_output=True, text=True, timeout=120))
    for repo in repos:
        r = runner(["gh", "api", "--paginate",
                    f"repos/{repo}/issues/comments?since="
                    f"{since:%Y-%m-%dT%H:%M:%SZ}&per_page=100",
                    "--jq", ".[] | {at: .created_at, q: .body, "
                    "u: .user.login, url: .html_url}"])
        if r.returncode:
            continue
        for d in (json.loads(x) for x in r.stdout.splitlines() if x[:1] == "{"):
            t = parse_time(d.get("at"))
            text = clean(d.get("q") or "")
            if d.get("u") == login and t and t >= since and text:
                yield {"source": "comment:" + str(d.get("url", "")),
                       "time": str(d["at"]), "text": text, "_t": t}


def collect(days, now=None, state=None, repos=(), login="", runner=None):
    now = now or datetime.datetime.now()
    since = now - datetime.timedelta(days=days)
    state = state or state_dir()
    rows = list(chat_rows(state, since)) + list(pain_rows(state, since))
    if login:
        rows += list(comment_rows(repos, login, since, runner))
    rows.sort(key=lambda r: r["_t"])
    for i, r in enumerate(rows, 1):
        r["id"] = i
        del r["_t"]
    return rows


def main(argv):
    days, repos = 14, [os.environ.get(k) for k in
                       ("BOARD_REPO", "PUBLIC_REPO")]
    a = list(argv)
    while a:
        k = a.pop(0)
        if k == "--days" and a and a[0].isdigit():
            days = int(a.pop(0))
        elif k == "--repos" and a:
            repos = a.pop(0).split(",")
        else:
            print(__doc__.splitlines()[3], file=sys.stderr)
            return 2
    login = os.environ.get("ROUTE_OWNER", "")
    if not login:
        print("ROUTE_OWNER unset: no comments collected", file=sys.stderr)
    for r in collect(days, repos=[x for x in repos if x], login=login):
        print(json.dumps(r))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
