#!/usr/bin/env python3
"""render-wiki-as-html.py: turn a folder of Markdown pages into a small
static website that looks and reads like Wikipedia (plan: wiki/plans/
wiki-viewer.md, card #69).

Usage: render-wiki-as-html.py WIKI_DIR OUT_DIR [--source-url URL] [--private DIR]
  WIKI_DIR      folder with README.md (the main page) and *.md pages
  OUT_DIR       where the HTML goes (created; old .html files replaced)
  --source-url  base URL for links that leave WIKI_DIR (e.g. the repo
                on GitHub, ending in /blob/main/wiki/); default: such
                links are shown as plain text
  --private     a second folder of pages (this server's private wiki):
                served at their own paths, listed under "Private"

Needs: python3-markdown (AlmaLinux BaseOS). Output is static files only:
no server code. A Content-Security-Policy allows only our own CSS and
script, so raw HTML in a page cannot run scripts.
Exit: 0 ok, 1 broken internal links (pages still written), 2 usage.
Master log (#2981, part of #1728): wiki-viewer.rendered (level 1 when the
number of pages changed, level 0 = no line) and wiki-viewer.failed (level 2:
broken links or a render error). Best effort: a missing or failing
tools/master-log changes nothing. Env MASTER_LOG_CMD replaces it (tests).
"""
import html
import json
import os
import posixpath
import re
import shutil
import subprocess
import sys
import time

import markdown

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
from atomic_write import write_atomic  # noqa: E402  (#4138: nav.js is shared by every page)

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "comms-app"))
from page_header import page_header, LIST_ICONS, HEADER_JS, USAGE_ROW  # noqa: E402 #3913: one header for app and wiki
SITE = "claude-setup wiki"
CSP = ("default-src 'none'; style-src 'self'; script-src 'self'; "
       "img-src 'self' data:; connect-src 'self'; base-uri 'none'; form-action 'self'")
LINK = re.compile(r'(href)="([^"#?]*)(#[^"]*)?"')


def master_log(kind, level, msg):
    """One master-log line, best effort; level 0 writes nothing."""
    if level < 1:
        return
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(HERE, "..", "..", "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "wiki-viewer", kind, str(level), "site", msg[:200]],
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


def count_html(out):
    n = 0
    for _d, _x, files in os.walk(out):
        n += sum(1 for f in files if f.endswith(".html"))
    return n


def pages(root):
    """Relative paths of all .md files, README first."""
    out = []
    for d, dirs, files in os.walk(root):
        dirs[:] = sorted(x for x in dirs if not x.startswith("."))
        for f in sorted(files):
            if f.endswith(".md"):
                out.append(os.path.relpath(os.path.join(d, f), root).replace(os.sep, "/"))
    out.sort(key=lambda p: (p != "README.md", p.count("/"), p))
    return out


def html_name(rel):
    return "index.html" if rel == "README.md" else rel[:-3] + ".html"


def title_of(text, rel):
    m = re.search(r"^# (.+)$", text, re.M)
    return m.group(1).strip() if m else os.path.basename(rel)[:-3]


def rewrite_links(body, rel, known, source_url, broken):
    """.md links between pages -> .html; links leaving the wiki -> source
    URL or plain text; missing pages are collected in `broken`."""
    here = posixpath.dirname(rel)

    def fix(m):
        attr, target, frag = m.group(1), m.group(2), m.group(3) or ""
        if not target or re.match(r"^[a-z]+:", target):      # anchor or http(s)/mailto
            return m.group(0)
        path = posixpath.normpath(posixpath.join(here, target))
        if path.startswith("../") or path == "..":
            if source_url:
                return f'{attr}="{html.escape(source_url + target, quote=True)}{frag}"'
            return 'class="outside" title="outside the wiki"'
        if path.endswith(".md"):
            if path not in known:
                broken.append(f"{rel} -> {target}")
                return 'class="broken" title="missing page"'
            rel_html = posixpath.relpath(html_name(path), here or ".")
            return f'{attr}="{rel_html}{frag}"'
        return m.group(0)
    return LINK.sub(fix, body)


def nav_data(all_pages, titles, private=()):
    """#4138: the page list, written once as nav.js. Each page used to
    carry the whole list (2142 lessons x 420K = 879M, growing with the
    square of the page count); now a page is the same size at any count."""
    rows = [[html_name(p), titles[p], "Private" if p in private else posixpath.dirname(p) or ""]
            for p in all_pages]
    return "window.WIKI_NAV = " + json.dumps(rows) + ";\n"


def sidebar(all_pages, titles, current, private=()):
    """Static part of the side menu; wiki.js fills the page list from nav.js."""
    here = posixpath.dirname(current)
    up = posixpath.relpath(".", here or ".")
    up = "" if up == "." else up + "/"
    return ('<nav class="side" data-up="%s" data-here="%s"><a class="logo" href="%sindex.html">%s</a>\n'
            '<a href="%ssearch.html">Search</a>\n</nav>') % (
        html.escape(up, quote=True), html.escape(html_name(current), quote=True),
        up, html.escape(SITE), up)


KINDS = {   # #2881: what the top banner says; PRIVATE = pages from --private
    "public": ("PUBLIC", "Public wiki page: safe to share, published with the repo."),
    "private": ("PRIVATE", "Private wiki page: this server only. Never copy it into the public wiki."),
    "mixed": ("PUBLIC + PRIVATE", "Search covers public and private pages; private hits are marked PRIVATE."),
}


def kind_of(rel, private):
    """The one rule: a page is private when it came from --private (#69)."""
    return "private" if rel in private else "public"


def topbar(kind, up):
    word, note = KINDS[kind]
    return (f'<div id="topbar">{page_header("Wiki", home=up + "../", icons=LIST_ICONS, links=True)}{USAGE_ROW}'
            f'<div class="kind {kind}" role="note" data-kind="{kind}"><b>{word}</b>'
            f'<span>{note}</span></div></div>')


def page(title, body, side, depth, footer, src="", kind="public"):
    up = "../" * depth
    return f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow">
<meta http-equiv="Content-Security-Policy" content="{CSP}">
<title>{html.escape(title)} - {html.escape(SITE)}</title>
<link rel="stylesheet" href="{up}wiki.css">
<script src="{up}theme.js"></script></head>
<body>{topbar(kind, up)}<input type="checkbox" id="menu"><label for="menu" class="burger">Menu</label>
{side}
<main data-page="{html.escape(src, quote=True)}"><h1 class="title">{html.escape(title)}</h1>
<div class="from">From {html.escape(SITE)}</div>
{body}
<footer>{footer}</footer></main>
<script src="{up}nav.js"></script><script src="{up}wiki.js"></script><script src="{up}header.js"></script></body></html>
"""


def generated_index(wiki):
    """Text of INDEX.md built from the pages' Index lines (#1428), or None.
    INDEX.md is not committed, so a fresh checkout lacks it; README names
    it without a link (#1492), the viewer serves it as INDEX.html. Built in memory: the source folder is not written."""
    import importlib.util
    tool = os.path.join(HERE, "..", "..", "tools", "build-wiki-index.py")
    if not os.path.isfile(tool):
        return None
    spec = importlib.util.spec_from_file_location("build_wiki_index", tool)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.build(wiki)


def render(wiki, out, source_url="", private_dir=""):
    src = {p: os.path.join(wiki, p) for p in pages(wiki)}
    made = None
    if "INDEX.md" not in src and "README.md" in src:
        made = generated_index(wiki)
        if made is not None:
            src["INDEX.md"] = None
    private = set()
    if private_dir:   # #69: this server's pages, at their own paths
        for p in pages(private_dir):
            if p != "README.md" and p not in src:
                src[p] = os.path.join(private_dir, p)
                private.add(p)
    all_pages = sorted(src, key=lambda p: (p != "README.md", p.count("/"), p))
    known = set(all_pages)
    texts = {p: (made if src[p] is None else open(src[p], encoding="utf-8").read())
             for p in all_pages}
    titles = {p: title_of(texts[p], p) for p in all_pages}
    broken, index = [], []
    os.makedirs(out, exist_ok=True)
    for name in ("wiki.css", "wiki.js", "theme.js"):
        shutil.copyfile(os.path.join(HERE, name), os.path.join(out, name))
    write_atomic(os.path.join(out, "header.js"), HEADER_JS)  # #4805: from page_header
    for d, dirs, files in os.walk(wiki):   # images pages show (e.g. usage-chart.svg)
        dirs[:] = [x for x in dirs if not x.startswith(".")]
        for f in files:
            if f.lower().endswith((".svg", ".png", ".jpg", ".jpeg", ".gif")):
                rel = os.path.relpath(os.path.join(d, f), wiki)
                os.makedirs(os.path.join(out, os.path.dirname(rel)), exist_ok=True)
                shutil.copyfile(os.path.join(d, f), os.path.join(out, rel))
    for p in all_pages:
        md = markdown.Markdown(extensions=["tables", "fenced_code", "toc", "sane_lists"],
                               extension_configs={"toc": {"permalink": False}})
        text = re.sub(r"^# .+\n", "", texts[p], count=1, flags=re.M)  # title shown above
        body = md.convert(text)
        heads = re.findall(r"<h2 id=\"([^\"]+)\">(.*?)</h2>", body)
        if len(heads) >= 3:   # Wikipedia-style contents box
            items = "".join(f'<li><a href="#{i}">{t}</a></li>' for i, t in heads)
            body = f'<div class="toc"><b>Contents</b><ol>{items}</ol></div>\n' + body
        body = rewrite_links(body, p, known, source_url, broken)
        changed = time.strftime("%Y-%m-%d", time.localtime(os.path.getmtime(src[p] or wiki)))
        footer = (f"Source: {'private wiki: ' if p in private else ''}{html.escape(p)}"
                  f" &middot; last changed {changed}")
        dest = os.path.join(out, html_name(p))
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "w", encoding="utf-8") as f:
            f.write(page(titles[p], body, sidebar(all_pages, titles, p, private), p.count("/"), footer, p, kind_of(p, private)))
        plain = re.sub(r"<[^>]+>", " ", body)
        index.append({"u": html_name(p), "t": titles[p], "x": html.unescape(" ".join(plain.split()))[:20000],
                      "p": p in private})
    write_atomic(os.path.join(out, "nav.js"), nav_data(all_pages, titles, private))
    with open(os.path.join(out, "search.json"), "w", encoding="utf-8") as f:
        json.dump(index, f)
    search_body = ('<input id="q" type="search" placeholder="Search the wiki" autofocus>'
                   '<ol id="hits"></ol>')
    with open(os.path.join(out, "search.html"), "w", encoding="utf-8") as f:
        f.write(page("Search", search_body, sidebar(all_pages, titles, "search.md", private), 0,
                     f"{len(all_pages)} pages", "", "mixed" if private else "public"))
    return all_pages, broken


def main(argv):
    args, opt = list(argv), {"--source-url": "", "--private": ""}
    for k in opt:
        if k in args:
            i = args.index(k)
            if i + 1 >= len(args):
                print(__doc__.split("\n\n")[1], file=sys.stderr)
                return 2
            opt[k] = args[i + 1]
            del args[i:i + 2]
    source_url = opt["--source-url"]
    if opt["--private"] and not os.path.isdir(opt["--private"]):
        print(f"render-wiki-as-html: no such folder: {opt['--private']}", file=sys.stderr)
        return 2
    if len(args) != 2 or not os.path.isfile(os.path.join(args[0], "README.md")):
        print(__doc__.split("\n\n")[1], file=sys.stderr)
        return 2
    before = count_html(args[1])
    try:
        done, broken = render(args[0], args[1], source_url, opt["--private"])
    except Exception as e:  # noqa: BLE001 -- log, then fail as before
        master_log("wiki-viewer.failed", 2, f"render failed: {type(e).__name__}: {e}")
        raise
    if broken:
        master_log("wiki-viewer.failed", 2, f"{len(broken)} broken links, first: {broken[0]}")
    else:
        n = count_html(args[1])
        master_log("wiki-viewer.rendered", 1 if n != before else 0,
                   f"pages changed: {before} -> {n}")
    print(f"render-wiki-as-html: {len(done)} pages -> {args[1]}")
    for b in broken:
        print(f"  broken link: {b}")
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
