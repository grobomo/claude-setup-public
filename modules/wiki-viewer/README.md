# wiki-viewer

Turns the wiki (folder of Markdown pages) into a static website that
looks like Wikipedia: serif titles, sidebar with every page, a
Contents box, search, phone-friendly menu. Plan: wiki/plans/
wiki-viewer.md (card #69).

Needs: `python3-markdown` (AlmaLinux BaseOS). Nothing else.

    sudo dnf install python3-markdown
    python3 -I render-wiki-as-html.py ../../wiki ~/wiki-html

Exit 1 = some links point to missing pages (listed; pages still
written). Links that leave the wiki folder become plain text, or real
links with `--source-url https://github.com/OWNER/REPO/blob/main/wiki/`.

Hidden from search engines: every page has `noindex, nofollow` (#69).

Safety: output is static files. Every page carries a
Content-Security-Policy that allows only our own CSS and script, so
raw HTML in a page cannot run a script. Search builds its results
with textContent.

How to reach the pages from a phone: still open (plan, question 1).

Tests: `tests/test_render_wiki_as_html.sh` (CI, AlmaLinux 10).
