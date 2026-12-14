# Lesson: do not add a flag when an existing state already routes the case (#340)

PR 86 added a boolean `changes` to route-prs and a new "waiting on worker" branch in the router. That hid the PR from the review list, but nobody fixed it: it sat forever. The better design reuses the state that already exists: the manager's request becomes a `fix` value ("change: TEXT"), so the existing fix run, the 2-per-PR limit and the "used up -> manager decides" path all apply with no new branch.

Second point: matching a comment on the word "change" is too loose (any comment saying "no change needed" would fire). Match a fixed prefix ("Manager") instead.

Check: before adding a flag, ask "which existing state is this a case of?". Mutate the match to the loose version and see a test fail (P23 here).
