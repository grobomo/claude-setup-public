# Lesson: check that a doc link resolves against git ls-files, not the disk (#1492)
Topics: wiki-and-docs testing

A gitignored generated file exists on the author's disk, so a link checker that tests the disk passes while GitHub shows a 404 (INDEX.md, #1428). Test links against `git ls-files`.

Check: tests/test_wiki_readme_no_dead_links.sh.
