# The "After deploy:" PR field (#1216)
<!-- Index: After deploy: PR field (#1216) || lines deploy-main runs after a merge: tests or listed scripts only -->

Plan: [deploy-agent.md](../plans/deploy-agent.md) card D. For a step a PR needs after the merge that is not root-owned (those stay gsu plans).

In the PR body, a line or heading `After deploy:` followed by one command per line (like `Live check:`, #1139):

    After deploy:
    - bash tests/test_my_thing.sh
    - tools/listed-script --flag x

`tools/deploy-main` step 7e runs `tools/run-after-deploy OLD NEW` as the claude user after the live checks.

- Snapshot: the first time the tool sees a merged PR it saves the lines to `after-deploy/PR.txt` in the deploy state folder. Later runs, and body edits after that, only read the snapshot. A PR with no field gets an empty snapshot, so adding the field later does nothing. The snapshot is taken at the first deploy run that contains the merge, not at the merge itself: a body edit in that gap still counts.
- Allowed lines: `bash tests/X.sh` (a tracked test, the same rule as a live check), or a tracked script listed in `tools/after-deploy-allowlist.txt` with plain-word arguments (no `..`, no absolute path, no shell characters). Anything else is skipped: the reason goes in the deploy log and on the card note; a skip is not a failure.
- Result: one note on the PR's card (secretary say), with the last 20 lines of each failed line. A failure files one `deploy` card "After deploy failed: #CARD (PR #N)", once per PR (deduped by title). Each PR runs once (`PR.done`).
- Adding a script to the allowlist is a reviewed change (protected path). Never list a script that takes a path or command as argument.

Test: `bash tests/test_run_after_deploy.sh`.

Not the same: manager follow-ups (#3945). `tools/after-deploy add PR TEXT` stores a note the manager wants once PR is live; right after run-after-deploy, deploy-main runs `tools/after-deploy notify OLD NEW`, and each stored PR whose squash commit ("(#PR)") is now on main becomes ONE secretary item (nothing runs by itself). A failed secretary call keeps it pending for the next deploy; `tools/after-deploy list` shows the pending ones. Test: `bash tests/test_after_deploy_followups.sh`.
