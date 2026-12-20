# 0148: wiki/README.md names INDEX.md without a link
<!-- Index: 0148 wiki/README.md does not link the uncommitted INDEX.md (404 on GitHub) -->
Topics: wiki-and-docs

Status: accepted, 2026-12-20 (card #1492, follows #1428).

Context: INDEX.md is generated and gitignored, so wiki/README.md's link to it was a 404 on GitHub and in the public copy.

Options:
1. CI on main rebuilds and commits INDEX.md. A bot commit on every merge, a generated file in history, needs a push token for main.
2. The publish step builds INDEX.md into the public copy. Fixes only the public copy, not the GitHub view of this repo.
3. README does not link it; it says where to find it (wiki viewer INDEX.html, or the build command).

Choice: 3. Nothing to run, no bot, no new failure mode, right in both views. The viewer now builds INDEX.html whenever the page is missing (no longer only when README links it), so the viewer keeps the index. tests/test_wiki_readme_no_dead_links.sh checks README links against git ls-files; tools/check-wiki-links.py no longer exempts INDEX.md.

Why: the index is a convenience for the viewer; GitHub readers have the hand-kept entries and the folder list.
