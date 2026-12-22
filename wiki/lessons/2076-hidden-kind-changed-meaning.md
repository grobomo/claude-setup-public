# Lesson: when a row kind changes meaning, re-check every filter that hides it (#2076)
Topics: workers general

The Stop hook shows me new worker flags, but it hides rows of kind "done". That was right when it was written: "done" meant "nothing to do".

Then #2017 changed what "done" means. A DONE ALREADY that passes the claim gate goes to Verify by itself, but a refused one stays with the manager. The kind stayed "done", so the hook still hid it. Three revert-check cards sat for 30 to 40 minutes, unlabelled, until I found them by hand.

The change to the writer was tested; nobody re-read the readers that filter on the old meaning. Same family as [retire a gate everywhere](1490-retire-a-gate-everywhere.md): there a label stopped gating, here a kind gained a second meaning.

Check: when a PR changes what a kind, state or label means, `grep` for every place that tests that value (filters, skips, "seen" marks) and list them in the PR.
