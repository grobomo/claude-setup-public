<!-- Index: runner/units README || the planner-run systemd unit drafts and how to add one (#2456) -->
# Runner units

Systemd user units for the runner. Both are drafts (#2266): nothing is installed. Installing is a manager step.

- `planner-run.service`: oneshot. Runs `start-planner-run --p0 1728` to draft P0 cards when workers starve. Times out after 1000 s.
- `planner-run.timer`: fires the service 5 min after boot, then every 5 min. The tick only checks; the starter posts at most once per 30 min.

## Add a unit

1. Write NAME.service and NAME.timer here. Start each with a comment saying whether it is installed.
2. Use `%h` for the home directory, never a fixed path.
3. Check them:

```
systemd-analyze --user verify \
  NAME.service NAME.timer
```

It works if it prints nothing. A missing ExecStart path is the usual warning on a host without the repo.
4. Add both to the list above and to Units and status in [../README.md](../README.md).
