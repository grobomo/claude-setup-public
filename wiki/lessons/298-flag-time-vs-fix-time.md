# Lesson: compare a flag's time with the fix's time before fixing again (#298)

**Lesson:** three worker flags (#294, #298, #323) all said "no repo (REPO or PUBLIC_REPO in board.env)". The workers' board.env files already had PUBLIC_REPO, written at 23:00. The flags were from 21:41 and 22:47, so the gap was already closed and only the cards were still parked. Before you debug a flagged error, put its time next to the mtime of the file it blames and the server changelog. If the fix came later, re-queue the card instead of fixing it again.

Check: `date -d @T` on the flag's `t`, `stat -c %y FILE` as the worker (through `tools/as-worker`), and grep the changelog for the file.

Related gotcha: a PR's CI can be red only because its branch is older than a fix on main. Compare with main's last run (`gh run list -b main`); if main is green, run `gh pr update-branch N` and let CI run again.
