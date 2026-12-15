# Lesson: an approval comment must name the commit it approves, and the gate must compare it to the head (#606)

The merge sweep refused every PR whose auto-review said `needs-main-review`, and nothing read the manager's later "Manager: OK" comment. So the manager merged those PRs by hand, which skipped the sweep's board verify (PR 385).

Fix: gate 4 of `tools/self-merge-pr --saved-review` now accepts a comment whose first line starts `Manager: OK` (after an optional `[L4 claude] ` tag) and names the current head (7+ hex). A bare "Manager: OK" or an OK on an older head is not enough: a push after the OK would otherwise ride on it (same idea as lesson 578-guard-checks-the-head).

Two smaller points:
- Only the first line counts, and it must start with the OK. "Not yet. Manager: OK abc1234" in the middle of a sentence is not an approval.
- Ask for anything that can fail (here `gh api user`) only when it can change the answer. Looking up the login before checking whether any OK exists turned a plain "no" into "cannot decide" when GitHub was slow; the sweep test caught it.

Limit: workers and the manager share one GitHub login, so the login check only keeps outsiders out; the tag (`[L4 claude]` vs `[L3 claudeN]`) is what tells them apart by habit.

Check: `bash tests/test_self_merge_pr.sh` ends with `fail=0` (cases tagged #606).
