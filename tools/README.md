# tools/

Scripts for the manager and workers. Each script's docstring has full usage.

## build-merge-batch (#1394)

Phase 1 of wiki/plans/batch-merge-train.md. Builds a batch of up to K approved PRs as squash commits on origin/main and records a token.

    tools/build-merge-batch N...
    tools/build-merge-batch --max K
    tools/build-merge-batch --from F
    tools/build-merge-batch --push

Dry run by default: builds, prints, pushes nothing. With --push it pushes batch/M12 and opens a DRAFT PR "batch: #a #b". The token is STATE_DIR/merge-batch/M12.json (base, prs with head and tree, tree, branch, pr). A PR joins only with a manager OK on its head, green finished CI and no "changes" auto-review. A conflicting PR is dropped. Test: tests/test_build_merge_batch.sh.
Batch merge (#1463): `hand-merge-pr N --batch TOKEN` merges a PR under a batch token (see its docstring); refusals and the T_i stop file are tested in tests/test_hand_merge_batch.sh.
Batch sweep (#1496): `route-merge-green-prs` calls `merge_batch_sweep.tick` before its per-PR loop. 2+ approved, green, behind-main PRs -> one batch via `build-merge-batch`, bisect state in `STATE_DIR/merge-batch/bisect.json`, merges via `hand-merge-pr --batch`. Tests: tests/test_merge_batch_sweep.py.
Single merger (#1590, supersedes the #1549 rebuild count): every batch build writes `STATE_DIR/merge-batch/PRIORITY` with files `["*"]` (`tools/merge_priority.py`); for up to 45 min `hand-merge-pr` (exit 3) and the sweep's single merge wait for every PR outside the batch, so main does not move under it. Removed when the batch lands or fails, or expires. See decision 0137.
Canary (#1896): `tools/canary setup OWNER/REPO` finds or creates the test issue (label `canary`, private repo only) and writes `~/.config/claude-setup/canary.env`; `post [MIN]` posts a token due in MIN minutes; `check` exits 0 if a reply naming the token came in time, 1 late or none, 2 not yet due, 3 no setup. How-to: wiki/howto/run-the-canary.md. Test: tests/test_canary.sh.

## Tools A-G

Every file or folder in tools/ whose name starts with a to g, one line each (#2386, part of #1728). Test: tests/test_tools_readme_a_g.sh.

- `accept-merged-decisions`: flip "accepts on merge" decision records to accepted once their PR is merged
- `after-deploy-allowlist.txt`: the scripts a PR's "After deploy:" line may run
- `alert-gh-limit`: raise one alarm per GitHub quota window from gh-limit-check
- `answer-flag`: answer a worker's FLAG on a card and hand it back to the workers
- `approval-queue`: one gsu plan and run for every card waiting on a sudo step
- `approve-pr`: the manager approves a PR's current head for the merge sweep
- `as-claude2`: run one command as the claude2 user, logged
- `as-worker`: run one command as a worker user, logged
- `assignment`: wrapper that runs assignment.py
- `assignment.py`: read-only view of which worker is on which card
- `atomic_write.py`: replace a state file all at once or not at all
- `audit-as-claude2`: check every sudo by claude went through as-worker
- `audit-board-writers`: static audit that each board field has one writer
- `audit-manager-day`: daily read-only audit of the manager's work
- `audit-manager-role`: weekly self-audit of the manager role
- `block_refs.py`: the blocker references unblock-cards can read
- `board`: the glanceable todo board (add, move and read cards)
- `board_card_repo.py`: which repo tools/board files cards in
- `board_repo.py`: the board repo OWNER/NAME for secretary say
- `build-merge-batch`: build a batch of approved PRs (dry run by default)
- `build-wiki-index.py`: build or check wiki/INDEX.md from the pages
- `build-wiki-topics.py`: build or check the wiki topic pages
- `canary`: live probe on a private test issue
- `card_images.py`: find and download screenshots attached to cards
- `card-repo-audit.allowlist`: tools that fail check-card-repo-audit today
- `card-repo-audit-modules.allowlist`: modules/ files that fail check-card-repo-audit
- `carry-pr-ok`: carry the manager's OK of a PR across clean main-merges
- `check-assignment-consistency`: report-only compare of board Now with routes.db
- `check-card-repo-audit`: find tools that read cards without board_repo
- `check-claims`: Haiku claim check for a reply before it is posted
- `check-comms-app-browser`: run the comms-app browser check before you push
- `check-container-exec`: check rootless podman can exec a script from a bind mount
- `check-file-modes`: check that private files are private
- `check-flip-live-diff`: a flip-live PR may change only one mode line
- `check-main-red`: file one revert card when main's head is red
- `check-manager-off-acceptance`: acceptance check for the manager-off run
- `check-manager-repo-project`: check the manager repo's Project has the Status columns
- `check-no-long-claude`: list claude processes older than 35 minutes
- `check-opt-drift`: read-only compare of modules/ in a git ref with the deployed tree
- `check-plan-phases`: wrapper that runs check-plan-phases.py
- `check-plan-phases.py`: open plans need a "## Phases" section
- `check-process-evidence`: does a PR body show the process it was started with
- `check-protected-paths`: does a change touch a protected path
- `check-queued-cards`: watch the Queued column
- `check-remote-worker-status`: is every remote worker's status set
- `check-steps-pins`: pinned python files may import only pinned repo modules
- `check-test-env-leaks`: find tests whose result depends on inherited env
- `check-test-tool-copies`: a test that copies a tool must copy what it imports
- `check-wiki-links.py`: every wiki page is indexed and every relative link exists
- `check-wiki-numbers`: fail when two records share a number prefix
- `check-workflow-images`: fail if a CI workflow pulls an image from Docker Hub
- `check-workflow-push-triggers`: fail if a workflow runs twice for one PR push
- `ci-only-tests.txt`: test files that run in CI only
- `ci-pick-jobs`: pick the test-modules jobs for a CI run
- `cl`: old path, forwards to modules/claude/lock/cl
- `claim-gate`: the evidence gate for shell posters
- `claim_gate.py`: the evidence gate on GitHub replies, for Python posters
- `claude-unattended`: old path, forwards to modules/claude/lock/claude-unattended
- `collect-deploy-evidence`: one evidence file for a deploy card
- `count-transcript-friction`: count hook blocks and error streaks in transcripts
- `cut-release`: plan or tag a release
- `cutover`: read or flip the per-pair cut-over switch
- `deadline`: add, finish and list manager deadlines; tick sends alerts
- `deploy-main`: apply merged main to the live tree, or roll back
- `desk-quickfix`: the quick fixes the live issue desk may run
- `dispatch-queued-cards`: let L2 decide worker-ok for Queued cards
- `doing`: set my task line in the todo app status
- `draft-shadow-reply`: one draft reply for the replies shadow
- `draft-weekly-process-note`: draft the weekly process note
- `draw-shadow-redo`: decide whether to redo a worker's card blind
- `dry-run-reminder`: book a dry run's end date and file a card when it ends
- `duty-ledger`: count the manager's hand duties
- `enable-pre-push-hook`: point this clone's git hooks at the tracked .githooks
- `error-tick-report`: name the causes of worker error ticks
- `fail-loud-pain-raise`: test stand-in for pain-raise that leaves a file
- `file-manager-reminders`: file a manager card when a reminder is due
- `file-standing-card`: file the first due standing job as a card
- `file-ux-walk-card`: open one "UX walk due" manager card
- `fill-pain-inputs`: shared writer for the pain sensor input files
- `find-ci-flake`: is this red CI job a known flake
- `find-relevant-notes`: find lessons and decisions that fit a text
- `finish-deploy-requests`: after a good approval run, move cards out of Pending approval
- `flag_retry.py`: retry a flagged card once when the flag is transient
- `flow-line`: collect pipeline metrics and check the alarms
- `gh-limit-check`: warn about GitHub rate limits
- `gh_limit.py`: run gh with a call log and rate-limit backoff
- `gh-shim/`: a stand-in `gh` for tests
- `github-review-report`: the mechanical part of the 6-hourly GitHub review
- `grade-worker-pr`: score a worker's PR on the rules a machine can check
