# Lesson: a load gate must check the machine the work runs on (#797)

The router paused remote worker claude5 on 2026-12-15 because THIS server had load 17, although the remote host (vps2) was idle (#722). `limits_high()` was one global gate: account limits plus local /proc load. One gate for every worker hides that the two inputs have different scope: account limits hit everyone, local load hits only local workers.

Fix: the account check stays global (tick level); the local-load check moved into `Router.limits(worker, now)` and the start loop, applied only when the roster host is "local". Remote workers keep `room()` (host up, below MAXCONC). The reason names the scope: "local busy: load high (17.0)".

Gotcha: the ctl `status` verb does not report remote load or RAM, so a remote start is not load-gated beyond room(). Adding that is a separate card.

Check: `bash tests/test_route_remote.sh`, section N: load 50 with one local and one remote worker -> remote starts, local does not.
