# Lesson: commit the work before a mutation check, so the restore cannot eat it (#515)

I broke the code on purpose three times, then restored with `git checkout -- FILE`. The file also held my whole uncommitted feature, so the restore deleted it and I had to write it again. Worker notes already say to restore with `git checkout`; that is only safe when the real change is committed first.

Rule: commit (a local WIP commit is fine), then mutate, run the tests, `git checkout -- FILE`. Apply one mutation at a time: my first loop stacked three, so later runs did not test what I thought they did.

Also: a grid test that only checks "cells tile" is not enough. Check that each cell link lands on a rows window that STARTS at the cell (floor(from) == from for the target view), or a link off by one hour passes.

Check:

```
git stash list
git status --short
```
