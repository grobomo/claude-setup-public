# Root cause analyses (RCA)

Why: fix the cause, not only the symptom (#128). Every bug fix
gets one page here. `tools/ship` (retired, 0056) refused a commit message that
says fix/fixes/fixed/bug/bugfix unless it has a line

    RCA: wiki/rca/NNNN-short-name.md

(the file must exist) or `RCA: none WHY` (3+ words, for trivial
fixes such as a typo). An auto-fix by run-health-checks (#523) needs
a page with the line `Auto-fix: ID` within 24 h, or the `rca-missing`
health check opens a card. Decision: [0038](../decisions/0038-rca-for-bug-fixes.md).

## Picking the number (#674)

Run `git fetch; tools/next-wiki-number wiki/rca` (same for `wiki/decisions`).
It prints the next free NNNN, counting origin/main and the files of open
PRs. Never count by hand: three times two PRs took the same number. CI
(`tools/check-wiki-numbers`) fails when two files share a number. If two
PRs still clash, the one merged second renames its file and fixes links.

## Make the page with the tool (#4484, RCA 0110)

    tools/new-rca-page SLUG KIND \
        --text "symptom" [--issue N]

Every page here also needs a row in `modules/pain/catalog.json` (`rcas`),
one in `tests/pain/rca-signals.json`, an OWNERS entry in
`tests/pain/test_catalog.py` and a scenario dir under
`tests/harness/scenarios/pain-NNNN-KIND`. The tool takes the next number,
writes the page from the template below plus all four, and runs
`tools/new-rca-page --check` (test_catalog.py, gen_scenarios.py --check,
test_rca_cases.py, about 3 s). Pre-push runs the same check when a push
touches wiki/rca or the pain rows. KIND is a key of `kinds` in the catalog.
A new `tests/*.sh` needs the hermetic header (`tests/lib/hermetic-header.sh`).

## Template (copy to NNNN-short-name.md)

    # NNNN: short name
    Correction: YYYY-MM-DD HH:MM CST
    Prevents: dl-xxxxxxxx
    (only if the user corrected us)
    Found: DATE CST, by WHO, issue #N. Fix: commit/ship.
    Auto-fix: ID      (only for an auto-fix; ID from the
                      queued item, e.g. cpu-load-20261215-0930)
    ## Symptom      what someone saw
    ## Timeline     when it started, when noticed, when fixed
    ## Cause chain  5 whys, down to the code line or design gap
    ## Why tests missed it
    ## Why nobody noticed sooner (missing alarm?)
    ## Fix          what changed, which test pins it
    ## Prevention   test, alarm or rule so this class can't recur;
                    each item done (link) or a board card
    ## System that prevents it   (#4782, pages from 0193 on)
    Enforced by: tools/X or tests/X or dl-xxxxxxxx   (what makes a repeat fail)
    Proof signal: METRIC: TARGET, e.g. "repeats per week: 0"
    Check: COMMAND (exit 0 = holds; #4882) or "manual WHY"

## The system that prevents a repeat (#4782, RCA 0193)

Ask after every mistake: what system stops it next time? "Be careful" is
not a system. Every page from 0193 on has a section `## System that
prevents it` with `Enforced by:` (a repo path such as tools/..., tests/...,
or a dl- key) and `Proof signal:` (a metric and a target with a number).
`tools/check-rca-system` lints it (pre-push hook when a push touches
wiki/rca); `tools/delegate` refuses "RCA: wiki/rca/X" when X lacks it.
`Check:` (#4882) is one command: `bash tests/X.sh`, `python3 -I tests/X.py`, `tools/NAME [args]`, `grep -q TEXT FILE` or `test -f FILE`; exit 0 means the signal holds, it must finish in 55 s. `tools/check-rca-proof` (clock job, every 6 h) runs it from 1 h after the page landed and raises one alert per failing RCA. `Check: manual WHY` is for a metric no command can read yet. Older pages are not checked.

## Closing a user correction (#4370)

A user correction (user-corrections.py, manager Stop hook) stays open until
a page here has BOTH lines, each on its own line:

    Correction: 2026-12-31 15:13 CST
    Prevents: dl-dae51c90

`Correction:` is the "when" printed in the hook message, character for
character. `Prevents:` (or the same line) needs a dl- key or #N. The page
counts from the working tree, origin/main or any open PR branch, so open
the PR early. Check: `user-corrections.py --facts` (in
modules/claude/continuous-work) prints nothing when no case is
open. Example: the page for the 15:13 CST Reddit-skip correction
is `0166-manager-skipped-reddit-check.md`.

## Pages
- [0001: secretary "since" mark stuck](0001-secretary-since-mark-stuck.md)
- [0002: log roles passed an empty CA path](0002-log-role-ca-cert-empty.md)
- [0003: one reply posted twice](0003-relay-double-post.md)
- [0004: log e2e fails only on the CI runner](0004-e2e-apparmor-rsyslog.md)
- [0005: ship pushed a tree it never checked](0005-ship-push-race.md)
- [0006: todo list showed Verify and Parked as Backlog](0006-list-verify-parked-as-backlog.md)
- [0007: status line and Now card named different issues](0007-status-line-now-card-drift.md)
- [0008: a // comment cut chat.js short](0008-chat-js-comment-cut-code.md)
- [0009: compaction ate the restart handoff](0009-handoff-archived-on-compact.md)
- [0010: secretary calls died "database is locked"](0010-secretary-db-locked.md)
- [0011: `done --react` was posted as reply text](0011-done-react-posted-as-text.md)
- [0012: browser checks showed one failure per ship](0012-screenshot-check-one-failure-per-ship.md)
- [0013: long replies cut or lost](0013-long-reply-cut.md)
- [0014: Now column still drifted from the status line](0014-now-column-four-writers.md)
- [0015: VPS2 stopped receiving logs after step 4](0015-log-receiver-wiped-by-sender.md)
- [0016: "[claude] reply" posted as a real comment](0016-placeholder-reply-posted.md)
- [0017: closing note hid the answer buttons](0017-closing-note-hid-ask.md)
- [0018: router stopped, PR list too big for one argument](0018-route-prs-argv-too-long.md)
- [0019: main CI red after merging PR 43 (push-only workflow)](0019-push-only-workflow-broke-main.md)
- [0020: router crashed on an empty usage percent](0020-router-crash-empty-limit.md)
- [0021: workers idle for hours at 91% weekly usage](0021-workers-idle-usage-cap.md)
- [0022: manager task line named a card not in Now](0022-manager-off-now-card.md)
- [0023: auto-review blind to a body-only fix](0023-auto-review-body-only-fix.md)
- [0024: status blocks vanish or float away from Now cards](0024-status-blocks-vanish.md)
- [0025: user screenshots were never opened by anyone](0025-screenshots-never-read.md)
- [0026: daily reflection refused (bare code fence)](0026-reflection-refused-bare-fence.md)
- [0028: stop-all did not save a remote worker's work](0028-remote-work-not-saved-on-stop.md)
- [0031: stacked gh shims looped, OOM took down the web app](0031-gh-shim-loop-oom.md)
- [0110: new RCA pages missed the pain rows and scenario](0110-rca-scaffold-missed.md)
- [0193: manager did chores by hand, asked the user after the rule](0193-manager-did-chores-by-hand.md)
- [0194: a user-priority delegate key had no card for 4.5 days](0194-planner-user-lane-missing.md)
