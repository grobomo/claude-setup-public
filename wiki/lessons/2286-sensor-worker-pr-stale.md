# Lesson: a stale-PR sensor reads a snapshot and treats drafts as exempt (#2286)
Topics: testing review-and-merge

RCA 0032: a worker PR waited 28 h. The sensor takes the PR list as a JSON file (gh pr list shape), so it never touches the network and tests need no stub. The limit comes from an env var, drafts are skipped, and bad input exits 1 (the pain cannot be shown gone).
