# Lesson: the claim gate judges each cited entry alone, so one sentence cites the one file that proves all of it (#1950)
Topics: board-and-github wiki-and-docs

Posting the #1950 result took more than ten tries. `tools/check-claims` judges each (claim, entry) pair on its own, and any "no" or "unclear" refuses the post (the loop around `judge(claim, ev)`). A quote copied word for word from the file skips the judge (`verbatim()`).

- "now has 2 lines; the new line forces PATH (evidence 1, 2)": file 1 had the line count, file 2 had the path. Each alone said "no". Two sentences, one entry each, passed.
- "Steps 1-3 are done (evidence 3, 5)": no single file showed three steps. A list with one fact per step passed.
- "refused as planned": the judge cannot see the plan, so "unclear". Quoting the refusal line passed.
- A kept file made with `ls -l X | cut -d" " -f9` showed the time, not the name (`ls` pads with extra spaces). The judge said "no" to "X is kept". `stat -c "%A %n" X` and labelled `echo "name: value"` lines passed.
- A path in the private wiki (`~/claude-setup-private/...:686`) was "evidence not found". Only repo and state-dir paths resolve (`read_file()`); `tools/keep-output sed -n 686p FILE` makes it citable.

Same family as [claims the gate can check](1728-claims-the-gate-can-check.md).

Check: before `say`, for every "(evidence N, M)" ask "does N alone prove the whole sentence?"; if not, split it. Kept output prints labelled lines, never a `cut` of `ls`.
