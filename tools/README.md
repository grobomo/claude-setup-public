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

Every file or folder in tools/ whose name starts with a to g, one line each (#2386, part of #1728). Test: tests/test_tools_readme.sh.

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
- `card_blocked.py`: tell if a card carries the blocked label (merge gate)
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
- `check-wiki-code-width`: fail on a wiki code line over 38 columns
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
- `close-duplicate-hub-cases`: close repeated open hub cases (dry run by default)
- `collect-deploy-evidence`: one evidence file for a deploy card
- `count-transcript-friction`: count hook blocks and error streaks in transcripts
- `create-group-beat-comments`: make the group-watch beat comments, one per node (#2838)
- `cut-release`: plan or tag a release
- `cutover`: read or flip the per-pair cut-over switch
- `check-retired-pair`: read-only check after a delete PR (#3029): fails if a named part of a pair (modules/cutover/retired-parts.txt) is still in an installer list or a file, or `$STATE/cutover/PAIR` is not `retired`. Never deletes. `tools/check-retired-pair builds`.
- `deadline`: add, finish and list manager deadlines; tick sends alerts
- `deploy-main`: apply merged main to the live tree, or roll back
- `desk-quickfix`: the quick fixes the live issue desk may run
- `delegate`: note a job for the planner (STATE_DIR/delegate.jsonl), prints its key dl-XXXXXXXX (#3346)
- `dispatch-queued-cards`: let L2 decide worker-ok for Queued cards
- `doing`: set my task line in the todo app status
- `draft-shadow-reply`: one draft reply for the replies shadow
- `draft-weekly-process-note`: draft the weekly process note
- `draw-shadow-redo`: decide whether to redo a worker's card blind
- `dry-run-reminder`: book a dry run's end date and file a card when it ends
- `duty-ledger`: count the manager's hand duties
- `enable-pre-push-hook`: point this clone's git hooks at the tracked .githooks
- `error-tick-report`: name the causes of worker error ticks
- `emit-stuck-card-lines`: write one master-log card.stuck line per card in Now for over 12 h with no card or PR change (state file; run by the clock job modules/clock/user-jobs-fast.d/emit-stuck-card-lines hourly; #2936)
- `fail-loud-pain-raise`: test stand-in for pain-raise that leaves a file
- `file-manager-reminders`: file a manager card when a reminder is due
- `file-standing-card`: file the first due standing job as a card
- `file-ux-walk-card`: open one "UX walk due" manager card
- `list-review-verdicts`: prints review verdicts with changed and looked files for the pain producer verdict-invalid (read only, #3140).
- `fill-pain-inputs`: shared writer for the pain sensor input files
- `verify-pain-chain`: read-only check that each line of the pain scorer chain.log links to the one before; exit 0 ok, 1 broken (names the first bad line), 2 missing file (#3136)
- `run-pain-detectors`: run every pain sensor once; read-only unless PAIN_DETECT_LIVE=1
- `find-ci-flake`: is this red CI job a known flake
- `find-relevant-notes`: find lessons and decisions that fit a text
- `finish-deploy-requests`: after a good approval run, move cards out of Pending approval
- `flag_retry.py`: retry a flagged card once when the flag is transient
- `flow-line`: collect pipeline metrics and check the alarms
- `follow-hub-events-to-master-log`: copy new hub events into the master log once each (cursor file; pain and case events get origin=masterlog; run by the clock job modules/clock/user-jobs-fast.d/follow-hub-events-to-master-log every 2 min; #2900, #2947)
- `gh-limit-check`: warn about GitHub rate limits
- `gh_limit.py`: run gh with a call log and rate-limit backoff
- `gh-shim/`: a stand-in `gh` for tests
- `github-review-report`: the mechanical part of the 6-hourly GitHub review
- `grade-worker-pr`: score a worker's PR on the rules a machine can check

## Tools H-Z

Every file or folder in tools/ whose name starts with h to z, one line each (#2387, #2394, part of #1728). Test: tests/test_tools_readme.sh.

- `hand-merge-pr`: the manager's merge of a protected-path PR
- `heal-user-manager`: probe the systemd user manager and repair its one known failure without sudo
- `import-board-to-hub`: the day-1 board import into the hub, in one run
- `install-shellcheck`: put the one pinned shellcheck into a folder
- `inventory-timers`: read-only list of every timer unit in the repo with owner, mark and last run
- `keep-output`: run a command and save its output as a file to cite as evidence
- `lib/`: shared Python helpers for the tools (deadline hub, doing notes)
- `link_paths.py`: turn bare repo paths in text into GitHub links
- `lint-env-files`: flag inline comments in systemd env files
- `lint-gh-needs-repo`: a gh pr/issue/run call in tools/ must name its repo
- `lint-gh-needs-repo.allow`: tools allowed to call gh without a repo, with the reason
- `lint-processes`: check the process pages in wiki/processes
- `list-inbound-attachments`: print inbound attachments and opened files as JSON (source for the unread-attachment producer)
- `record-attachment-event`: append an inbound-attachment or opened-file line for list-inbound-attachments (#3147)
- `list-lessons`: print the index of wiki/lessons
- `list-status-block-cards`: print the card numbers that have a fresh status block (source for the state-mismatch pain producer, #3139).
- `list-wiki-review-pages.py`: pick the pages for the nightly wiki review
- `live-desk-prompt.md`: the prompt for the live issue desk
- `local-tests.d/`: per-card configs mapping changed files to the local tests they need
- `login-remote-worker`: set up and log in one worker account on a remote host
- `log-memory-hogs`: record who uses memory when RAM or swap runs low Also adds a master-log line (resource.swap or resource.ram, #2909).
- `log-server-change`: add one row to the server changelog repo
- `major_digest_rules.py`: the rule table of what counts as a major event
- `manager-off`: stop claude-wake from starting the manager for a while
- `master-log`: the one writer of the master log (`add PART KIND LEVEL SUBJECT MSG [EV]`, jsonl, self-rotating; #2892)
- `master-log-baseline`: learned baseline for the master log, shadow mode (#2894)
- `mark-hub-late-read`: mark deadline-late hub messages read
- `measure-batch-ratio`: the merge batch train's landed/built ratio as JSON
- `measure-cards-with-pr`: cards moved to Now per hour and the share that opened a PR
- `measure-ci-per-merge`: CI minutes per merge
- `measure-manager-actions`: how many manager actions happened in the worker path
- `measure-merge-wait`: how long approved PRs wait to merge
- `measure-reply-wait`: reply time and age of the user's items
- `measure-worker-busy`: busy percent per worker on every host
- `merge_batch_bisect.py`: what to do after a merge batch's CI result
- `merge_batch_sweep.py`: the merge sweep's batch step
- `merge_batch_tokens.py`: which PRs a live batch token names
- `merge_lock.py`: the one merge lock every merger shares
- `merge_priority.py`: the batch train's priority hold on other merges
- `move-manager-cards`: one-time move of manager cards to the manager repo
- `network-flake-patterns.txt`: regexes for errors that mean the network was down, not a real failure
- `next-wiki-number`: the next free number for a numbered wiki folder, checking main and open PRs
- `pain-raise`: send one pain signal to the hub
- `phase5-export-events`: write the hub events file that phase5-measure reads
- `phase5-measure`: Phase 5 targets and clean days, read-only
- `phase5-ready`: go/no-go checks before a Phase 5 shadow flip
- `phase5-preflight`: read-only, one BLOCK line per thing that blocks the Phase 5 shadow start (#2634)
- `plan_files.py`: the repo file paths named in a card's plan
- `plan-missing-files`: list plan step files that are absent at a git ref
- `planner-filed`: what the planner filed (wrapper for modules/phase5/planner_inputs.py)
- `planner-input-check`: check the planner's inputs (wrapper for modules/phase5/planner_inputs.py)
- `planner-would-file`: what the planner would file (wrapper for modules/phase5/planner_inputs.py)
- `post-daily-briefing`: build the daily briefing and post it once a day
- `post-major-digest`: the twice-daily digest of major events
- `pr-conflict-files`: the files that conflict when a PR is merged into main
- `print-hub-tasks`: print the hub GET /tasks body (source for the state-mismatch pain producer, #3139).
- `promote-release`: move prod to a release tag
- `propose-add-worker`: size the worker pool from RAM and ask for one more account when needed
- `read-card`: print a card like a person reads it, with reactions
- `read-earlyoom-kills`: print earlyoom's kill lines from the journal
- `reap-worker-orphans`: stop worker processes that lost their parent
- `reddit`: old path to the Reddit reader in modules/claude/research
- `reddit_hold.py`: shared Reddit broker rules (PR body queries, summaries, merge wait; #3032)
- `refresh_slot.py`: the one branch-refresh slot the merge sweep and hand-merge-pr share
- `render-consent`: fill the consent template from one access profile
- `report-admission-shadow`: the RAM admission gate's shadow decisions
- `report-ask-answers`: how the user answers button questions
- `report-card-flow`: how fast cards move and where workers wait
- `report-ci-health`: the CI health loop report
- `report-client-timeouts`: fetches the phone app gave up on, by hour
- `report-clock-job-times`: clock job run times (p95, max) against their timeouts; flags p95 over half; read-only
- `report-fold-progress`: list each fold row in wiki/inventory/timers.tsv as done or open (job file or runner line); read-only
- `report-idle-minutes`: empty-queue idle minutes per worker
- `report-l1-dispatch`: what L2 dispatch did, for the daily reflection
- `report-no-cards-causes`: why workers sat with no cards
- `report-pain-margins`: print one phone-width line per sensor in the rewards store, lowest margin first (read-only; #3105)
- `report-pain-surprise`: print the day's merged count, then its surprise, e.g. `merged 7 (+1.4)`; raw only under 7 days of history; a `below floor for N days` line at or under the floor (read-only; #3151)
- `report-pr-workflow-times`: minutes per workflow over the last 50 PR runs
- `report-reflection-cost`: daily reflection cost against its caps
- `report-subagent-models`: which model each subagent really ran on
- `report-worker-signals`: the weekly signals line per worker
- `rerun-network-flakes`: rerun CI runs that failed only on network errors
- `retarget-stacked-prs`: point stacked worker PRs at main once their base PR is merged
- `review-worker-pr`: an automatic review of a worker's PR
- `route-act`: board and GitHub side effects for the router
- `route-start-park`: park a stale dirty checkout before route-start
- `route_admission.py`: RAM admission control for the router
- `route-cards-to-workers`: give each idle worker its next card
- `route-if-run-ended`: start a router pass as soon as a local worker run ends
- `route-merge-green-prs`: merge green worker PRs on each timer tick
- `route-prs`: list a worker's PRs for a card as JSON
- `route-start`: start a worker on one card
- `route-stop`: stop a worker started by route-start
- `run-after-deploy`: run each merged PR's "After deploy:" lines and report on its card
- `run-capped`: run a command under a memory and time cap and report its peak
- `run-deep-review`: deep review of a frozen rc tag, one subagent per module
- `run-deep-review-agent`: one fresh read-only reviewer for one module
- `run-live-checks`: run each merged PR's "Live check:" lines and report on its card
- `run-live-desk`: the live issue desk
- `run-local-tests`: run the local tests for the files a branch changed
- `run-mutation`: a mutation check in a temp copy of the tree
- `run-pain-e2e`: run the pain end-to-end scenarios
- `run-phase5-shadow-tick`: one tick of the replies shadow
- `run-phase5-replies-new-tick`: one tick of replies under new (does nothing unless cut over)
- `run-phase5-review-new-tick`: one tick of review under new (does nothing unless cut over)
- `run-quickstart-blocks`: run every command block of a how-to page in one shell
- `run-release-audit`: the release audit list as one command
- `run-runner-tests`: run each runner test file in its own process
- `run-worker-exam`: run one worker exam item
- `save-worker-wip`: push a worker run's work before it is killed
- `save-worker-wip-run`: the part of save-worker-wip that runs as the worker
- `scan-allowlist.txt`: reviewed false positives for the private-data scan
- `scan-for-private-data.py`: find secrets and personal data before publishing
- `secretary`: feed Claude GitHub updates one at a time and relay replies
- `select-ci-jobs`: which test-module CI jobs a change needs
- `self-merge-pr`: a worker merges its own PR when every gate passes
- `set-issue-priority`: set an issue's Priority field, only if empty
- `setup-worker-account`: give a new worker account its setup
- `shadow-report`: counts and the gate result of one pair's shadow
- `shellcheck-all-shell-files`: lint every tracked shell file at warning level
- `shellcheck-ci`: run shellcheck at the project severity
- `silent-watch`: flag a silent worker run early
- `sketch-draw`: draw a sketch one shape at a time
- `snap-live-app`: screenshot the live comms-app and run the UX checks
- `spike-claude-p-caps`: spike: which run caps `claude -p` enforces
- `spike-claude-p-handoff`: spike: can a hook trigger the handoff under `claude -p`
- `spike-claude-p-hooks`: spike: which hooks fire under `claude -p`
- `spike-claude-p-in-unit`: spike: `claude -p` login kept in a memory-limited unit
- `spike-claude-p-memory-scope`: spike: per-run memory scope under `claude -p`
- `steps-to-pending`: move a card with a steps file on main to Pending approval
- `stop-all-claude`: stop or resume every Claude on the server
- `summarize-cpu-load`: load against Claude sessions and test runs
- `swap-live-tree`: replace the live tree by a clone of main
- `sync-worker-rules`: check a worker has the same global rules file as the manager; the clock job `sync-worker-rules` (hourly) runs it with `--fix` for each local worker that differs (#2654)
- `tail_error.py`: the useful part of a failed command's output
- `unblock-cards`: lift blocked from cards whose blockers are done
- `update-pr-branch-if-stale`: merge main into a red PR's branch before a fix run
- `usage-pace`: how hard the manager may work, given the weekly usage limit
- `watching`: list the cards the user has open right now
- `watch-verify`: verify a card when its trigger condition happens
- `worker-alarm`: alarm when a worker sits idle or stuck
- `worker_card.py`: checks on a card before a worker takes it
- `write-browser-tar-env`: print the browser pin file check-comms-app-browser reads
- `write-gsu-install-plan`: print a gsu plan that installs or updates gsu
- `write-qa-notes`: post the 24 h QA status notes that are due
- `write-pain-readings`: write pain sensor readings into the rewards store (#3054)
