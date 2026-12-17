# Lesson: a field added to a remote script shows nothing until that script is deployed; the reader must say why, not print "?" (#921)

#827 added cpu/ram/disk to worker-ctl status on VPS2 and a row for it in the comms app. The app change went live on merge; the VPS2 change waits in the deploy queue (wiki/queue/deploy-requests.json, card 827) for the user's approval. Until then the router has nothing to save, and the app's always-shown VPS2 row printed "cpu ? / ram ? / disk ?". It looked like a bug in the numbers, not "not deployed yet".

Rule: when one side of a feature ships later (a remote host, a sudo deploy), the reading side must show a plain reason for "no source" ("no data yet", "no data since 14:05"), and the PR should say which side waits for which deploy.

Check: `tests/test_comms_stat_rows.sh` -- no host file gives "VPS2: no data yet", a stale file "no data since HH:MM".
