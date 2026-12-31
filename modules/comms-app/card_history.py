"""Card history from data already fetched (#4666, dl-ef7b743d, part of #1728).

Pure module: no network, no model summary. build(events, comments)
returns a dict:
- "milestones": one line per milestone, newest last, time in US Central
  ("2026-12-31 09:05 CST carded by manager: why -- #4666").
- "people": user comments and open questions, body in full.
- "fold": one line "N automated notes" for router, planner and status
  notes (None when there are none).
events: dicts {at, kind, by?, text?, url?}; at is ISO 8601 (UTC "Z" ok);
kind is one of KINDS (board and PR events). comments: dicts
{at, author, body, url?}. A comment is automated when its body starts
with a bot tag like "[L4 router]"; one with an "<!-- ask:" marker is an
open question and stays in full.
"""
import re
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

try:
    TZ = ZoneInfo("America/Chicago")
except ZoneInfoNotFoundError:  # no tzdata: fixed CST, no DST
    TZ = timezone(timedelta(hours=-6), "CST")
KINDS = {
    "carded": "carded", "started": "started", "pr_opened": "PR opened",
    "ci_red": "CI red", "ci_green": "CI green", "sent_back": "sent back",
    "merged": "merged", "deployed": "deployed", "verified": "verified",
    "closed": "closed", "user_answer": "user answered",
    "decision": "decision",
}
BOT_TAG = re.compile(r"^\s*\[(L\d|router|planner|status|bot)\b[^\]]*\]", re.I)
ASK = "<!-- ask:"


def when(at):
    """ISO time -> 'YYYY-MM-DD HH:MM CST' (CDT in summer)."""
    t = datetime.fromisoformat(at.replace("Z", "+00:00")).astimezone(TZ)
    return t.strftime("%Y-%m-%d %H:%M %Z")


def is_bot(c):
    return bool(BOT_TAG.match(c.get("body") or ""))


def milestone(e):
    line = when(e["at"]) + " " + KINDS[e["kind"]]
    if e.get("by"):
        line += " by " + e["by"]
    if e.get("text"):
        line += ": " + e["text"]
    if e.get("url"):
        line += " -- " + e["url"]
    return line


def build(events, comments):
    evs = sorted((e for e in events if e.get("kind") in KINDS),
                 key=lambda e: e["at"])
    people, bots = [], 0
    for c in sorted(comments, key=lambda c: c["at"]):
        body = c.get("body") or ""
        if is_bot(c) and ASK not in body:
            bots += 1
            continue
        people.append({"at": when(c["at"]), "author": c.get("author", ""),
                       "question": ASK in body, "body": body,
                       "url": c.get("url", "")})
    return {"milestones": [milestone(e) for e in evs], "people": people,
            "fold": ("%d automated notes" % bots) if bots else None}
