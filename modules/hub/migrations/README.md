# Hub migrations

<!-- Index: Hub migrations README || numbered SQL files for the hub database -->

Part of the [hub module](../README.md) (plan: wiki/plans/rebuild-phase-1.md, part of #1728).

## Files

- `001-init.sql`: first schema: tables event, task, lease, deadline, case and message, with their indexes.
- `002-case-v2.sql`: adds pain and case columns (fingerprint, source, severity, signal count, subjects, timestamps, attempts).
- `003-case-v3.sql`: rebuilds the case table and adds a unique index so only one open case exists per fingerprint.
- `004-task-hold.sql`: adds the optional `hold` column to task.
- `005-fence.sql`: adds the fence table and an `epoch` column on event (epoch fence).
- `006-message-read.sql`: adds the optional `read_at` column to message (NULL = unread).

## Rules

`store.py` applies the files in number order, each in one transaction, and records them in `schema_version`. Running them twice is a no-op. Never edit an applied file: add the next number.

## Check it

```
python3 -I tests/hub/test_store.py
```

Run it from the repo root.
