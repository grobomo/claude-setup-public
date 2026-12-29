# Lesson: a check that lists only some columns calls every other card "missing" (#763)
Topics: deploy-and-services

The status-now check read `board list Now Verify Done`, so a task line naming a card in Parked or Pending approval, or one closed and archived, looked "not in Now". It was a false alarm, again and again, with each fix covering one case.

- Name the real fault, not its absence: the #166 bug is a worked card sitting in Queued. Fail on that and nothing else.
- A leftover task line for a finished card is noise; a card in Now whose PR merged minutes ago is merge lag.
- Test each exemption and its neighbour that must still fail (Queued, PR merged 2 h ago).
