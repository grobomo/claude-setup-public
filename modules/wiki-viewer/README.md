# wiki-viewer

Turns the wiki (folder of Markdown pages) into a static website that
looks like Wikipedia: serif titles, sidebar with every page, a
Contents box, search, phone-friendly menu. Plan: wiki/plans/
wiki-viewer.md (card #69).

Parts:

- `render-wiki-as-html.py`: the renderer. Run: `python3 -I render-wiki-as-html.py WIKI OUT`.
- `wiki.css`: the Wikipedia-like look, copied next to the pages.
- `wiki.js`: builds the sidebar page list from `nav.js` (one shared file, written by the renderer, #4138), Contents box, search and phone menu, copied next to the pages.
- `theme.js`: light/dark toggle (saved in localStorage; default follows the system), loaded in the head.
- `tests/`: `test_render_wiki_as_html.sh`.

Needs: `python3-markdown` (AlmaLinux BaseOS). Nothing else.

```
sudo dnf install python3-markdown
P=render-wiki-as-html.py
python3 -I $P ../../wiki ~/wiki-html
```

Exit 1 = some links point to missing pages (listed; pages still
written). Links that leave the wiki folder become plain text, or real
links with `--source-url https://github.com/OWNER/REPO/blob/main/wiki/`.

Top bar (#2881): every page shows a fixed "Claude todo" link back to the app, a PUBLIC or PRIVATE banner (private = a page from `--private`) and a light/dark button.

Hidden from search engines: every page has `noindex, nofollow` (#69).

Safety: output is static files. Every page carries a
Content-Security-Policy that allows only our own CSS and script, so
raw HTML in a page cannot run a script. Search builds its results
with textContent.

How to reach the pages from a phone: still open (plan, question 1).

Tests: `tests/test_render_wiki_as_html.sh` (CI, AlmaLinux 10).

## Master log (#2981)
`render-wiki-as-html.py` writes `wiki-viewer.rendered` (level 1, only when the page count changed) and `wiki-viewer.failed` (level 2: broken links or a render error) to `tools/master-log`. A quiet run writes nothing; a missing or failing writer changes nothing.

## Comment on selected text (#1616)

Served by the comms app, a page lets you select text with the phone's own select (or double tap a block), tap **Comment**, and write. The app posts it as a comment on the page's card: `lessons/NNNN-x.md` goes to card NNNN; any other page goes to the card in env `WIKI_COMMENT_ISSUE` (none set: the button stays hidden). The comment quotes the text, names the section, links back, and hides a W3C TextQuoteSelector (`exact`, `prefix`, `suffix`) in a marker. On later loads wiki.js finds each quote and highlights it; tap the highlight to read the comment. A quote that no longer matches is listed under "Comments on changed text". No JS library. Static copies (no app) show none of this. Tests: `modules/comms-app/tests/test_wiki_comments.py`; real browser: `tools/check-wiki-comment-browser OUT_DIR`.

## First steps

```
sudo dnf install python3-markdown
cd modules/wiki-viewer
P=render-wiki-as-html.py
python3 -I $P ../../wiki ~/wiki-html
```

It worked if `~/wiki-html/index.html` exists and the exit code is 0. Then run `bash modules/wiki-viewer/tests/test_render_wiki_as_html.sh`.
