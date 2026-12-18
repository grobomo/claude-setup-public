# Lesson: split a slow CI job by measured step time, not by name (#1380)
Topics: workers testing

`continuous-work` ran 464-578 s against a 10 min limit. Three steps (route_cards 122 s, start_claude_work 83 s, board 69 s) were 55 percent of it, so grouping "by module" would have made lopsided jobs. Per-step seconds come cheaply from the jobs API (`gh api repos/OWNER/REPO/actions/runs/ID/jobs`, fields started_at and completed_at per step); no log parsing.

Splitting keeps job names prefixed with the old name: tools/select-ci-jobs reads paths from each job's own YAML, so selection follows the split with no list to update.

Check: compare the sorted `run:` lines of old and new jobs with diff; remove one line and the diff must fail.
