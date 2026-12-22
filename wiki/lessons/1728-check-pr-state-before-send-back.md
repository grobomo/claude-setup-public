# Lesson: read a PR's state before writing a send-back; docs and test PRs can merge before the review (#1728)
Topics: workers board-and-github
<!-- Index: Lesson: check PR state before a send-back (#1728) -->

On 2026-12-22 the manager wrote a send-back for PR 1793 (a report rerun). The PR had already merged on green at 06:38 UTC: low-tier PRs (docs, tests) merge through the sweep without waiting for the manager. PRs 1796 and 1797 also merged before their review item reached the manager. A send-back on a merged PR goes nowhere: the worker is free and no fix run starts.

Check: before writing changes, run `gh pr view N --json state,headRefOid`. If it says MERGED, file the needed change as a new p0 or follow-up card (`tools/board add`), not as a send-back.
