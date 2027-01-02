# RCA: Chain test reuses a deleted credential
<!-- Index: RCA: Chain test reuses a deleted credential || #4856 -->

## Symptom
The signed change in the console chain test reused the survey's credential file, which the runner deletes at stop, so the test went red at the PR 4285 head.

## Timeline
The runner began deleting its credential file at stop (console-session-sign-in phase 4). The chain test (#1199) still passed one file to both the survey and the change. The conf did not list console_runner.py, run_survey.py, sign_in.py or credential_intake.py, so the test did not run when those changed; it went red at the head of PR 4285 (#4856).

## Cause chain (5 whys)
1. The change refused the file: missing or unreadable.
2. The survey's Runner.stop had already deleted it.
3. The test assumed the file lives on between two sessions.
4. The test was not rerun when the runner changed.
5. Its local-tests conf listed only run_change, change_summary and the test.

## Why tests missed it
The trigger rows did not cover the modules the chain runs.

## Why nobody noticed sooner (missing alarm?)
No alarm: run-local-tests only runs a test whose watched files change.

## Fix
The test checks the survey's file is gone, takes a second intake at its own path for the change, and deletes it at the end. The conf gets rows for the four modules. A kept file was rejected: it would sit on disk through the customer wait between survey and change.

## Prevention
The new check fails if Runner.stop stops removing the file (mutation shown in the PR).

## System that prevents it
Enforced by: tests/test_console_signed_change_chain.sh
Proof signal: ci_failing: 0 red runs of the chain test
Check: bash tests/test_console_signed_change_chain.sh
