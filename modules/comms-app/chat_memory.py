"""chat_memory: one shared keyword search over every saved receptionist
chat, the live file and its rotated files (#4259, part of #1728).

Pure functions: no server, no globals. A caller passes the state dir.
Files read: receptionist-chats.jsonl (live) and receptionist-chats.jsonl.*
(rotated; any suffix). One JSON object per line with "q", "a", "at"; a
line that is not valid JSON or not such an object is skipped.
"""
import glob, json, os

LIVE = "receptionist-chats.jsonl"


def chat_files(state_dir):
    """Oldest first: rotated files by mtime then name, the live file last."""
    live = os.path.join(state_dir, LIVE)
    rotated = [p for p in glob.glob(glob.escape(live) + ".*") if os.path.isfile(p)]

    def key(p):
        try:
            return (os.path.getmtime(p), p)
        except OSError:
            return (0, p)
    files = sorted(rotated, key=key)
    if os.path.isfile(live):
        files.append(live)
    return files


def read_rows(state_dir):
    """All good rows, oldest first (file order, then line order)."""
    rows = []
    for path in chat_files(state_dir):
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                for line in f:
                    try:
                        d = json.loads(line)
                    except ValueError:
                        continue
                    if isinstance(d, dict):
                        rows.append(d)
        except OSError:
            continue
    return rows


def search(state_dir, query, limit=20):
    """Turns whose question or answer holds every word of query (case
    blind), newest first, at most limit: [{"q", "a", "time"}]. An empty
    query or a limit under 1 gives []."""
    words = str(query or "").lower().split()
    if not words or not isinstance(limit, int) or limit < 1:
        return []
    hits = []
    for i, d in enumerate(read_rows(state_dir)):
        q, a = str(d.get("q") or ""), str(d.get("a") or "")
        text = (q + "\n" + a).lower()
        if all(w in text for w in words):
            hits.append((str(d.get("at") or ""), i, {"q": q, "a": a, "time": str(d.get("at") or "")}))
    # "at" is a sortable local time string; the file/line index breaks ties
    hits.sort(key=lambda h: (h[0], h[1]), reverse=True)
    return [h[2] for h in hits[:limit]]
