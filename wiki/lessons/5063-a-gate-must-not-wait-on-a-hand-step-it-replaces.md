# Lesson: a hold must never wait on a PR that only a hand step can move, when the card removes that step (#5063)
Topics: workers

#4883 automates the review of needs-main-review PRs but was held on two of them. When a gate waits on X, ask what moves X; if it is the thing being built, the gate is a deadlock. Check: tests/test_after_gate_review_verdict.sh R1.
