# Lesson: a send-back stands until a new commit; only an .ok file clears it (#1340)

route-prs takes the newest comment WITH the marker after the head commit, so plain manager comments never cancel it (tests P26, P26b). Comment "Manager: OK" does not clear it either: all actors share one login, so only tools/approve-pr's .ok file is an identity (#879, test P29b).

Topics: workers testing
