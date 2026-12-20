# Lesson: do not compare a count to a count of a different population (#808)
<!-- Index: Lesson 808: do not compare a count to a count of a different population -->

The admission gate denied a start with "running 2 >= 2" while two cards waited and the cap was 3. It compared `running` to `queued`, but `queued` counts only cards not yet started, so the two never overlap. The right question is "is anything waiting?" (queued > 0) and "is there room?" (running < cap). The shadow data for #660 was skewed until this was fixed.

Check: before writing `a < b`, say what each side counts and whether a running item is in both. If one side excludes the other's members, test the two facts separately.
