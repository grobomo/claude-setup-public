# Why is worker X idle? (#1571)
<!-- Index: Why is worker X idle? Read router-last.txt (#1571) -->

Read `STATE/router-last.txt` (STATE is `~/.local/state/claude-setup` on the manager account). It holds the last tick's router output: why each worker is idle, which cards are held and why. The first line is `router start TIME end TIME rc N`; the rest is the output, cut to the last 2000 lines. The tick before is in `router-last.prev.txt`. Both are overwritten each tick (only ticks with `ROUTE_ENABLED=1`), so no dry run that races the route lock is needed.

Written by `router_capture` in `modules/claude/continuous-work/wake-idle-claude.sh`; the same output also still goes to `claude-work.log`.
