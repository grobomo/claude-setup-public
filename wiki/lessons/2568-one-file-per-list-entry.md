# Lesson: a list many PRs append to should be a folder with one file per entry (#2568)
Topics: testing

Shared append-only lists (retired-units.txt, allowlist.txt) conflict whenever two PRs are open. One file per entry removes the conflict (decisions 0065, 0176, 0194). **Lesson:** when moving the list, add a check that each file's content matches its name, and mutate the reader (make it skip the folder) to prove a test notices.
**Gotcha:** `cat dir/* | while read` runs in a subshell, so a `changed=1` set inside is lost; loop over the files with `done < "$f"` instead.
