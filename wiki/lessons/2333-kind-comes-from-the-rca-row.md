# Lesson: take a sensor's pain kind from the catalog's rcas row of its source, not from the card text or the kinds.sensor field (#2333)
Topics: pain testing

Card #2333 said `worker_pr_stale` is a catalog kind. It is not: worker-pr-stale watches RCA 0032, and `modules/pain/catalog.json` maps `rcas.0032.kind` to `past_due` (whose `sensor` field names a different sensor, past-due). A test that looked the kind up by `kinds[*].sensor == "worker-pr-stale"` crashed with an empty list.

Rule: in a raise test, derive the expected `--kind` from `catalog.rcas[SOURCE].kind`. One kind can have several sensors; the `sensor` field names only one.
