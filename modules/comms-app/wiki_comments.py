"""wiki_comments.py: comment on a selected piece of a wiki page (#1616).

The wiki page (modules/wiki-viewer/wiki.js) sends the selected text as a
W3C TextQuoteSelector {exact, prefix, suffix}
(https://www.w3.org/TR/annotation-model/#text-quote-selector). This module
checks it, builds the GitHub comment (a readable quote plus a hidden
marker holding the selector and the comment text) and reads the markers
back for one page. Pure functions, stdlib only: no gh calls here.
"""
import json
import os
import re

PAGE = re.compile(r"[A-Za-z0-9_./-]{1,120}\.md")
ANCHOR = re.compile(r"[A-Za-z0-9_-]{0,80}")
MARK = re.compile(r"<!-- wiki-quote:(\{.*?\}) -->", re.S)
EXACT_MAX, CTX_MAX, TEXT_MAX = 500, 64, 2000


def check(d):
    """-> (error or None, clean dict) for a POSTed comment."""
    page = d.get("page")
    if not (isinstance(page, str) and PAGE.fullmatch(page)) or ".." in page.split("/") or page.startswith("/"):
        return "bad page", None
    out = {"page": page}
    for k, mx in (("exact", EXACT_MAX), ("prefix", CTX_MAX), ("suffix", CTX_MAX)):
        v = d.get(k, "")
        if not isinstance(v, str) or len(v) > mx or (k == "exact" and not v.strip()):
            return "bad " + k, None
        out[k] = v
    t = d.get("text")
    if not isinstance(t, str) or not t.strip() or len(t) > TEXT_MAX:
        return "bad text", None
    out["text"] = t.strip()
    a = d.get("anchor", "")
    if not (isinstance(a, str) and ANCHOR.fullmatch(a)):
        return "bad anchor", None
    out["anchor"] = a
    h = d.get("heading", "")
    out["heading"] = " ".join(h.split())[:100] if isinstance(h, str) else ""
    return None, out


def card_for(page, default=None):
    """Issue number of the card a page is about: lessons/NNNN-x.md names
    its card; any other page uses `default` (env WIKI_COMMENT_ISSUE)."""
    m = re.fullmatch(r"lessons/(\d+)-[^/]*\.md", page)
    if m:
        return int(m.group(1))
    return default


def page_url(page, anchor):
    """Link back, relative to the app (no host: see wiki rules)."""
    p = "wiki/" + ("" if page == "README.md" else page[:-3] + ".html")
    return p + ("#" + anchor if anchor else "")


def build_body(c):
    """GitHub comment text (without the server's [who] tag)."""
    q = " ".join(c["exact"].split())
    q = q[:200] + ("..." if len(q) > 200 else "")
    sec = f' section "{c["heading"]}"' if c["heading"] else ""
    # The marker is JSON inside an HTML comment: "--" is escaped
    # so the text can never end the comment early.
    sel = json.dumps({"page": c["page"], "exact": c["exact"], "prefix": c["prefix"],
                      "suffix": c["suffix"], "t": c["text"]}, ensure_ascii=True)
    sel = sel.replace("--", "-\\u002d")
    return (f'Wiki comment on `{c["page"]}`{sec}:\n\n> {q}\n\n{c["text"]}\n\n'
            f'Link: {page_url(c["page"], c["anchor"])}\n'
            f'<!-- wiki-quote:{sel} -->')


def parse(comments, page):
    """Markers of `page` in GitHub comment dicts -> list for the page JS."""
    out = []
    for cm in comments or []:
        ms = MARK.findall(cm.get("body") or "") if isinstance(cm, dict) else []
        if not ms:  # ours is the last one: typed text cannot fake it
            continue
        try:
            s = json.loads(ms[-1])
        except ValueError:
            continue
        if not isinstance(s, dict) or s.get("page") != page:
            continue
        out.append({"id": cm.get("id"), "exact": str(s.get("exact", "")),
                    "prefix": str(s.get("prefix", "")), "suffix": str(s.get("suffix", "")),
                    "text": str(s.get("t", ""))})
    return out


def default_issue():
    v = os.environ.get("WIKI_COMMENT_ISSUE", "")
    return int(v) if v.isdigit() else None
