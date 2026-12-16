# Lesson: a log line that promises an action must check the actor exists (#698)

The merge sweep logged "its worker rebases it (router fix run)" for a conflicting PR every tick for 45+ min. The card had no worker-ok label, so the router never tracked it and no fix run ever started. The log line was true only for routed cards, and nobody looked at it because it sounded fine.

Rule: before a message says "X will do Y", check that X exists (here: a row for the card in "routes" of router-heartbeat.json). If not, say so and raise one alert per state (per PR head), not per tick. Unknown (file unreadable) counts as OK, so a missing heartbeat does not alert everything.

Check: tests/test_route_merge_green_prs.sh "conflict, no route" cases.
