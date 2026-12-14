# Lesson: a manual dry run of a locked periodic job can make the real run skip (#382)

The router takes a flock each tick. While checking why two new cards showed "no-cards", I ran `route-cards-to-workers --dry-run` by hand. It held the same lock, so the real tick a moment later logged "another route run is active" and routed nothing. That looked like a second bug, but it was my own check getting in the way. The dry run itself showed the right answer (claude2 gets #407, claude3 gets #408), and the next real tick routed both.

Check: before a manual dry run, look at `systemctl --user list-timers claude-wake.timer`; if a tick is due within a minute, wait for it, then read the log instead. After a dry run, a "another route run is active" line at the same minute is expected, not a fault.
