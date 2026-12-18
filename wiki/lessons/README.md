# New lessons: one file per lesson (#318)

Lessons 1 to the end of [lessons.md](../lessons.md) stay there. A new lesson is a NEW FILE here, never an edit to lessons.md. Why: every PR that appended to the end of lessons.md made all other open PRs conflict (GitHub ignores `merge=union` on the merge button, see https://github.com/orgs/community/discussions/9288). Two PRs that add different files never conflict.

How to add one:
- File name: `CARD-short-slug.md`, e.g. `318-one-file-per-lesson.md`. The card number keeps names unique between workers (a running "next number" would collide).
- First line: `# Lesson: the point in one sentence (#CARD)`. Then the story, a "Check:" line, as in lessons.md.
- Do not add a line to an index. This folder is indexed as a whole: run `tools/list-lessons` to print the list (title per file, newest card last).

Lesson files are not edited later except by a dated "Update" line (same rule as lessons.md).
- Add a line `Topics: a b` right under the first line: one or more topic names, taken from the right-hand side of `wiki/topics.map` (e.g. `Topics: workers testing`). `tools/build-wiki-topics.py --check` fails CI for a record without it.
