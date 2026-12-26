"""scores_view.py: Scores screen S1, read-only (#3239, plan C6).

Reads report.json (written by modules/pain/scorer/report-reader.py)
and returns four cards in a fixed order: safety, flow, honesty, cost.
Values are shown as copied, never combined: no total, no sum, no
rank. A missing or bad file gives "no data" four times, never 0.
"""
import html
import json

ORDER = ("safety", "flow", "honesty", "cost")
BANNED = ("total", "sum", "overall", "score")
SHOWN = {"ok": "", "stale": "stale", "no data": "no data"}


def load(path):
    """-> {name: {"status": ..., "values": {...}}} for the four names."""
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        sc = data["scores"]
    except (OSError, ValueError, KeyError, TypeError):
        sc = {}
    out = {}
    for name in ORDER:
        c = sc.get(name) if isinstance(sc, dict) else None
        st = c.get("status") if isinstance(c, dict) else None
        if st not in SHOWN:
            out[name] = {"status": "no data"}
            continue
        vals = c.get("values")
        vals = {str(k): v for k, v in vals.items()
                if str(k).lower() not in BANNED} if isinstance(vals, dict) else {}
        if st == "ok" and not vals:
            st = "no data"
        out[name] = {"status": st, "values": vals} if st != "no data" else {"status": st}
    return out


def render(view):
    cards = []
    for name in ORDER:
        c = view[name]
        rows = ""
        if c["status"] == "stale":
            note = '<p class="note">stale</p>'
        elif c["status"] == "no data":
            note = '<p class="note">no data</p>'
        else:
            note = ""
            for k, v in sorted(c["values"].items()):
                cls = ' class="prev"' if k.startswith(("week_ago", "prev")) else ""
                rows += "<li%s>%s: %s</li>" % (cls, html.escape(k), html.escape(str(v)))
            rows = "<ul>%s</ul>" % rows
        cards.append('<section class="card" id="score-%s"><h2>%s</h2>%s%s</section>'
                     % (name, name, note, rows))
    return "".join(cards)
