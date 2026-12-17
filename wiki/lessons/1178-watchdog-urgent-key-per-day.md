# Lesson: a once-per-day alert needs its own state keyed by date, not the 6 h cap (#1178)

The urgent tier remembers `{key: local date}` in watchdog-state.json. A failed send stores nothing, so the next run retries. Keys that clear are dropped, so a returning alarm may alert again the same day.

**Lesson:** a fake command that logs its args before failing counts failed calls too; assert both calls and results.
