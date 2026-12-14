# Lesson: when every worker repeats the same mistake, grep the prompt they are given before fixing their PRs (#331)

After the #318 move to one file per lesson, worker PRs 51 and 54 still added lessons to the frozen wiki/lessons.md, and the manager moved them by hand, PR by PR. The cause was one line in `tools/route-start` (the prompt every worker run gets): "Add a Lesson to wiki/lessons.md". A layout change that forgets the prompt keeps producing the old layout, however many PRs get fixed.

Check: when two workers make the same mistake, run `grep -n WORD tools/route-start tools/worker_card.py` for the thing they got wrong, fix the line there, and add a CI test that fails on the old pattern (here: `tests/test_lessons_layout.sh` caps the lessons in lessons.md at 100), so a missed prompt shows up as a red check with the fix in its message.
