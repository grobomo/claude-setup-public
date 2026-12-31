"""chat_topics: a short topic key for every receptionist chat turn, and
a recent.md block that shows the current topic first (#4522, dl-74404fc6,
part of #1728). Pure functions: no server, no globals, no model call.

A turn's key is:
- "#N" when the text names a card;
- else the key of an older topic that shares a content word with it
  (the user named it, so recall);
- else, with no content word (or a short message inside the gap), the
  topic of the last turn when it was less than GAP seconds ago;
- else new: the top two content words, or "chat-TIME" with no words.
After a gap a short message with nothing to match is a NEW topic, so
older topics never leak into it.
"""
import re

GAP = 30 * 60
SHORT_WORDS = 6
STOP = frozenset("""about above after again also another because been before being
below between both build could does doing done down each even every from have having
here into just know like look make more most much must need only other please really
should show some still such take tell than that their them then there these they
think this those through under until very want wants well were what when where which
while will with would your yours screenshot picture image thanks thank okay yes""".split())
CARD = re.compile(r"#(\d+)")
WORD = re.compile(r"[a-z][a-z0-9-]{3,}")


def words(text):
    """Content words, most frequent then longest first."""
    seen = {}
    for w in WORD.findall(str(text or "").lower()):
        if w not in STOP:
            seen[w] = seen.get(w, 0) + 1
    return sorted(seen, key=lambda w: (-seen[w], -len(w), w))


def key_set(key):
    return set(CARD.findall(key)) | set(key.split("+")) if key else set()


def assign(text, prev, now):
    """Topic key of a new turn. prev: [(ts, key)] oldest first, key
    never empty; now: epoch seconds."""
    m = CARD.search(str(text or ""))
    if m:
        return "#" + m.group(1)
    ws = words(text)
    for ts, key in reversed(prev):
        if key and not key.startswith("#") and set(ws) & set(key.split("+")):
            return key  # the user named an older topic
    last_ts, last_key = prev[-1] if prev else (None, "")
    fresh = last_ts is None or now is None or now - last_ts >= GAP
    short = len(str(text or "").split()) <= SHORT_WORDS
    if last_key and not fresh and (not ws or short):
        return last_key
    if ws:
        return "+".join(sorted(ws[:2]))
    return "chat-%d" % int(now or 0)


def replay(rows):
    """[(ts, key)] for logged rows [{"q":, "ts":}], oldest first."""
    prev = []
    for r in rows:
        prev.append((r.get("ts"), assign(r.get("q"), prev, r.get("ts"))))
    return prev


def clip(s, n):
    s = " ".join(str(s or "").split())
    return s if len(s) <= n else s[:n - 3] + "..."


def render(rows, key, now, turns=6, older=8):
    """Lines for recent.md. rows: logged turns (q, a, at, ts), oldest
    first; key: topic of the turn being answered."""
    keys = [k for _, k in replay(rows)]
    last = rows[-1].get("ts") if rows else None
    gap = "none" if last is None or now is None else "%d min" % ((now - last) // 60)
    out = ["Newest topic: %s (gap since the last turn: %s)" % (key, gap),
           "Turns of the newest topic (answer about this one):"]
    mine = [i for i, k in enumerate(keys) if k == key][-turns:]
    out += ["- %s\n  user: %s\n  you: %s" % (rows[i].get("at", ""), clip(rows[i].get("q"), 400),
                                            clip(rows[i].get("a"), 400)) for i in mine] or ["(none: a new topic)"]
    out.append("Older topics (one line each; open one only if the user names it):")
    idx = {}
    for i, k in enumerate(keys):
        if k != key:
            idx[k] = i
    for k, i in sorted(idx.items(), key=lambda kv: -kv[1])[:older]:
        n = keys.count(k)
        out.append("- %s (%d turn(s), last %s): %s" % (k, n, rows[i].get("at", ""), clip(rows[i].get("q"), 80)))
    if not idx:
        out.append("(none)")
    return out
