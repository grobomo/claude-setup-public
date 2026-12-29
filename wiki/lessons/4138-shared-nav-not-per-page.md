# Lesson: a list of every page copied into every page grows with the square of the page count; ship it once and test that page size stays flat (#4138)
Topics: wiki-and-docs testing

The wiki renderer put the full sidebar (every title) in each HTML page. At 2142 lessons each page was about 420K and lessons/ alone took 879M of a 29G disk (#4138). The fix writes the list once as nav.js and lets wiki.js build the menu.

- Reusable check: render N pages and few pages, compare one page's size (test 24 in modules/wiki-viewer/tests/test_render_wiki_as_html.sh). A size test catches the growth; content greps do not.
- Gotcha: the page list now needs JavaScript; without it the menu still has the home and Search links.
