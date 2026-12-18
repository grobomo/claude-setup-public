"""Core of the social secretary (#191): friend files, due list, dates.

One Markdown file per friend in a private notes repo. No third-party
packages. No network: the page, timer and Claude summary call this.

File format (made-up example):

    name: Ann Example
    every_days: 14
    birthday: 03-15
    date: 06-01 Wedding anniversary

    ## 2026-12-01
    Talked about her new garden.

Header = "key: value" lines up to the first "## " heading.
Notes = "## YYYY-MM-DD" headings, each followed by free text.
"""
import datetime as dt
import re
import subprocess
from pathlib import Path

NOTE_HEAD = re.compile(r"^## (\d{4}-\d{2}-\d{2})\s*$")
SLUG_OK = re.compile(r"^[a-z0-9][a-z0-9-]*$")


def parse_friend(text):
    """Text of one friend file -> dict (name, every_days, dates, notes)."""
    f = {"name": "", "every_days": None, "dates": [], "notes": []}
    cur = None
    for line in text.splitlines():
        m = NOTE_HEAD.match(line)
        if m:
            cur = [m.group(1), []]
            f["notes"].append(cur)
        elif cur is not None:
            cur[1].append(line)
        elif ":" in line:
            key, _, val = line.partition(":")
            key, val = key.strip(), val.strip()
            if key == "name":
                f["name"] = val
            elif key == "every_days" and val.isdigit() and int(val) > 0:
                f["every_days"] = int(val)
            elif key in ("birthday", "date"):
                md, _, label = val.partition(" ")
                if re.fullmatch(r"\d{2}-\d{2}", md):
                    f["dates"].append((md, label.strip() or key))
    f["notes"] = [(d, "\n".join(b).strip()) for d, b in f["notes"]]
    return f


def load_friends(directory):
    """All *.md in directory -> {slug: friend}. Skips README.md."""
    out = {}
    for p in sorted(Path(directory).glob("*.md")):
        if p.stem.lower() != "readme":
            f = parse_friend(p.read_text(encoding="utf-8"))
            f["name"] = f["name"] or p.stem
            out[p.stem] = f
    return out


def last_contact(f):
    days = [dt.date.fromisoformat(d) for d, _ in f["notes"]]
    return max(days) if days else None


def days_overdue(f, today):
    """Days past the due day (0 = due today); None if not due."""
    if not f["every_days"]:
        return None
    last = last_contact(f)
    if last is None:  # never talked: due now
        return 0
    over = (today - last).days - f["every_days"]
    return over if over >= 0 else None


def next_occurrence(md, today):
    """Next date (today counts) for a "MM-DD" yearly date."""
    month, day = int(md[:2]), int(md[3:])
    for year in (today.year, today.year + 1):
        try:
            d = dt.date(year, month, day)
        except ValueError:  # 02-29 in a non-leap year -> 28 Feb
            d = dt.date(year, month, 28)
        if d >= today:
            return d
    raise ValueError("bad date " + md)


def upcoming_dates(f, today, within=14):
    """[(days_away, label)] for dates 0..within days ahead, soonest first."""
    out = []
    for md, label in f["dates"]:
        away = (next_occurrence(md, today) - today).days
        if away <= within:
            out.append((away, label))
    return sorted(out)


def today_list(friends, today, within=14):
    """The "Today" view: {"due": [(slug, overdue)], "dates": [(slug, away, label)]}.
    Most overdue first; nearest date first."""
    due, dates = [], []
    for slug, f in friends.items():
        o = days_overdue(f, today)
        if o is not None:
            due.append((slug, o))
        dates += [(slug, a, label) for a, label in upcoming_dates(f, today, within)]
    due.sort(key=lambda x: (-x[1], x[0]))
    dates.sort(key=lambda x: (x[1], x[0]))
    return {"due": due, "dates": dates}


def today_payload(friends, today, within=14):
    """today_list as the JSON the page shows, stamped with the day it is for."""
    t = today_list(friends, today, within)
    return {"date": today.isoformat(),
            "due": [{"id": s, "name": friends[s]["name"], "overdue": o} for s, o in t["due"]],
            "dates": [{"id": s, "name": friends[s]["name"], "away": a, "label": lb}
                      for s, a, lb in t["dates"]]}


def search(friends, query):
    q = query.strip().lower()
    return [s for s, f in friends.items() if q in f["name"].lower() or q in s]


def friend_path(directory, slug):
    """Path of one friend file; refuses anything but a plain slug."""
    if not SLUG_OK.match(slug):
        raise ValueError("bad friend id")
    return Path(directory) / (slug + ".md")


def add_note(directory, slug, date, text):
    """Append a dated note. Lines of the text that look like a heading or
    a header key are indented so a note can never forge a new note."""
    dt.date.fromisoformat(date)
    p = friend_path(directory, slug)
    if not p.is_file():
        raise FileNotFoundError(slug)
    safe = "\n".join(" " + ln if ln.startswith("#") else ln
                     for ln in text.strip().splitlines())
    if not safe:
        raise ValueError("empty note")
    old = p.read_text(encoding="utf-8").rstrip("\n")
    p.write_text(f"{old}\n\n## {date}\n{safe}\n", encoding="utf-8")
    return p


def commit_note(repo, path, message):
    """git add + commit that one file in the notes repo."""
    rel = str(Path(path).resolve().relative_to(Path(repo).resolve()))
    subprocess.run(["git", "-C", str(repo), "add", "--", rel], check=True)
    subprocess.run(["git", "-C", str(repo), "commit", "-q", "-m", message,
                    "--", rel], check=True)


def summary_input(directory, slug):
    """What the Claude summary call may see: that one friend's file, nothing else."""
    return friend_path(directory, slug).read_text(encoding="utf-8")
