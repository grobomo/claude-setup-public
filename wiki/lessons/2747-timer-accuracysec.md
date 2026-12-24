# Lesson: set AccuracySec=1s in any systemd timer timing test (#2747)
Topics: deploy-and-services testing

A timer defaults to AccuracySec=1min, so fires are coalesced and OnUnitActiveSec=5 did not give a 5 s rhythm (first try: one fire every 15-45 s). Set AccuracySec=1s, and write the commands exactly as run, with every wait, so the counts in the result can be checked against them. See wiki/howto/systemd-oneshot-start-limits-spike.md.
