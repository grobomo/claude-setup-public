# Lesson: when a limit answer shows no spent resource, block the likeliest one, not everything (#4577)
Topics: workers shell-and-scripts

A primary answer whose `rate_limit` read shows nothing at 0 usually means GraphQL points ran out in between. Blocking every gh call for it also stops REST calls that would work. Block only GraphQL for a fixed time (GH_LIMIT_UNSEEN_S, 900) and log the hit kind (primary or secondary) so the callers can be ranked later.
Check: tests/test_gh_limit.sh GL35, GL35b.
