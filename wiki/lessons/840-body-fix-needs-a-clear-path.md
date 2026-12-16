# Lesson: every send-back needs a way to clear that matches its cause (#840)

The merge sweep cleared a "changes" send-back only on a newer commit. An auto-review that failed only on PR body checks (lesson, source, mutation line) could never clear: the worker fixed the body, pushed nothing, and the PR waited until a hand merge (PR 614).

Fix: the sweep reruns tools/grade-worker-pr when the send-back is an auto-review and only body checks failed; a pass clears it. The "Fixes:" list is ignored: the reviewer writes it for every send-back (PRs 621, 623, 625), so keying on its absence cleared nothing. A body change gets a new auto-review anyway, which repeats any real code fix. Code checks (tests, ascii, width, size) still need a push, because a body edit cannot fix them.

Rule: when a gate can be failed by something other than a push, give it a re-check for that thing, and keep the check list for "what a body edit can fix" explicit (BODY_CHECKS) so a new check defaults to needing a push.

Rule 2: build the test from the real artifact (the PR 625 review text), not from what you assume it looks like. The first version passed its own tests and missed every real case.

Check: `bash tests/test_route_merge_green_prs.sh` (the "#840" cases).
