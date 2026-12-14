# Lesson: cancel CI runs that a newer push made moot (#256)

On 2026-12-14 every worker PR sat at "checks pending" for 15+ minutes. GitHub Actions was healthy. The cause was our own queue: 32 queued runs, 5 of them for main. Every merge started a full 25-job test-modules run, and the free plan runs only 20 jobs at once (https://docs.github.com/en/actions/reference/limits). So one run fills every slot, and stale runs block fresh PR runs.

Rule: a workflow that runs on every push gets a `concurrency` group per ref with `cancel-in-progress: true`. A newer push to the same branch makes the older result useless. Only PR checks gate merges; nothing reads main's old runs.

Check: when PRs wait, count queued runs per branch (`gh run list -s queued --json headBranch`) before blaming GitHub.
