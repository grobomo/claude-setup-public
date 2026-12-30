# RCA 0096: QA notes said "live since" for a docs-only PR (#4328)
<!-- Index: RCA 0096 QA notes "live since" for a docs-only PR (#4328) -->

Topics: workers deploy-and-services

## Symptom
The QA watch note on #1422 said "Deploy: live since 2026-12-19 18:08 CST" for PR #1157, which changed only docs and a test: nothing of it was deployed. The user asked to make QA watch comments clear (chat 2026-12-30). Count: 1 known case. How many other open QA watch cards got the same line is not counted: worker tokens cannot read the board repo (404), so the manager should count it on the board.

## Cause chain (5 whys)
1. Why the wrong line? `deploy_time()` in tools/write-qa-notes returned "live since TIME" for any merged PR naming #N.
2. Why any PR? It took the newest merged PR plus the first deploy-main.log "deployed" line after the merge time. That line means "main was deployed", not "this PR's files were deployed".
3. Why not the files? The function was written (#1140) to answer "when", and never asked "what". The PR's file list was not fetched.
4. Why did the reader trust it? The line named no PR, no hash and no file, so nothing in it could be checked.
5. Why no test caught it? The tests in tests/test_write_qa_notes.py only asserted "live since" appears after a deploy line; no fixture had a docs-only PR.

## Why the system let it happen
A status line that states a fact (live) without the evidence (PR, hash, files) cannot be checked by a reader, so a wrong one looks right.

## Fix (#4328)
The Deploy line names the PR and short merge hash and lists the PR's files (gh pr view --json files, cached in the state dir). Every file under wiki/, tests/, tools/local-tests.d/ or ending .md: "docs only, nothing deployed (PR N)". gh down: "files unknown", never a guess. Test: tests/test_write_qa_notes_deploy_line.py.
