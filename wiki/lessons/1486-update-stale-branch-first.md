# Lesson: red CI on a stale branch may be a bug main already fixed (#1486)
Topics: workers

A PR behind main can fail on a bug that main fixed since (#1385: merge_batch_tokens import, fixed by #1479). Before spending a fix run, the router runs `tools/update-stale-pr-branch`: behind main and main green -> `gh pr update-branch`, not counted as a fix run. Once per PR; red again after the update -> a normal fix run.

**Lesson:** check "is it my change or a stale base?" first; a cheap update beats an agent run.
