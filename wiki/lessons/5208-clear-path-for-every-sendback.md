# Lesson: every send-back reason needs its own clear rule, not the reused marker's (#5208)
Topics: workers testing

A send-back that copies an existing marker inherits that marker's clear rule (a push). If the ask is about CI state, the fix may not be a push (a body edit turns lint green), so the PR waits forever. Give each ask type a clear rule matching its cause, and test cause fixed by a non-push route.

Check: tests/test_route_merge_green_prs_ci_red_cleared.sh (a): red ask, green at the same head, merged.
