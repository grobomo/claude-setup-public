# Lesson: an empty .out plus a launcher error means the run never began, so do not score or retry it (#1816)
Topics: workers shell-and-scripts
<!-- Index: Lesson: launcher failure is not a run failure (#1816) || start failed, alarm once, probe every 10 min -->

- A dead user manager made `systemd-run --user --scope` fail: every run ended with an empty `CARD.out` and one error line in `CARD.err`. The router read that as a parse error (split) or a card failure (worker) and started again every tick.
- **Lesson:** classify a failed child by where it died. Launcher errors (systemd-run, as-worker, sudo) are the host's fault: log "start failed", do not charge the card.
- **Lesson:** a retry loop needs a breaker. After 2 starts in a row fail, alarm once and let one probe through per 10 min; any run with output closes the breaker.
- Test it with fake launchers and a mutation per rule (classifier, alarm threshold, one-alarm marker, probe wait). State: `STATE/start-fails.json`.
