# Lesson: copy the sibling parts-test and keep module folders in its conf (#2414)
Topics: testing

The READMEs-name-their-parts test (#2381) worked unchanged for two more modules: loop over modules, list `git ls-files` top level, grep each name in backticks, and take the README path from an env var so a mutation can point at a doctored copy. Tracked files only, so __pycache__ never counts.
