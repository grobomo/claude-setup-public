# Lesson: a shadow detector job runs check before build, so the last hour is judged against yesterday's baseline, not one that already learned it (#2930)
Topics: monitoring testing

- `tools/master-log-baseline build` writes only baseline/PART.json; only `check` writes shadow.jsonl. A job that runs just `build` never builds shadow data.
- Run `check` first (skip it until a baseline exists, or the first run flags every kind as new), then `build`.
- Test with the real tool under a temp `XDG_STATE_HOME`, not a stub: the empty-log, baseline and new-kind cases run the tool from start to end.
