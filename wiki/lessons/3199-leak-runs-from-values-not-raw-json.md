# Lesson: a 40-char leak match must read string values, not raw JSON text, or the shared keys give false hits (#3199)
Topics: testing security

The held-out leak check (plan wiki/plans/pain-heldout-weekly.md) retires a scenario when a 40-char run of its input is in PR text. Run against the repo's 33 pain scenarios as raw file text, 29 of them hit: every expect.json holds the same keys (`"owner": "ingest",` then `"runbook": "diagnose-only"`) and that is over 40 chars. Taking runs from the JSON string values only gives 0 false hits over 436 runs. Also skipped: runs with under 8 distinct characters (spaces, dashes).

Check: `bash tests/test_heldout_import_leak.sh`; changing `RUN = 40` to 12 in heldout_leak.py makes its false-hit case fail.
