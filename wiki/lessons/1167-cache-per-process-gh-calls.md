# Lesson: a value fetched "once per process" is fetched once per call when the tool is run per item (#1167)

route-prs cached the login in a module variable, but the router starts one route-prs process per PR, so `gh api user` ran 5.8 times a minute. Cache a value that never changes in the state dir with an age limit (1 h), not in memory. For a call that many tools make (board sync-now), a stamp file with the inputs fingerprint and a short age lets repeat callers skip the read, as long as a board write still forces one (the write drops the shared copy).
