# Lesson: when a cap counts cards, count only the ones that pass dedup and the count gate (#1050)

In the first test of the UX filer, "5 findings, cap 3" failed because I ran the input twice and the second run legitimately filed the two waiting findings (count 2). The cap applies per run, and skipped findings must not use a slot, or a dupe at the top would starve a new finding behind it.

Check: select (gate, then dedup), then cut to the cap; test one run with 5 findings and a second run for the waiting ones.
