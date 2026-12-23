# Phase 1 mutation checks and 10 claim runs, rerun (#2231, part of #1728)
<!-- Index: Phase 1 mutation rerun: 4 hub mutants and 10 claim runs || closes gap 3 of the Phase 1 exit report; the read-then-write mutant survives test_claim_race.py (#2231) -->

Gap 3 of wiki/howto/phase1-exit-report.md: the mutation checks and the 10 claim runs were not rerun for the exit report. Rerun on a dev clone (not the live host) on 2026-12-22, on main, one after another under `nice -n 10`. Mutants are made with tools/run-mutation (a temp copy; the tree is never touched). No source was changed. Output is cut to the last lines.

## Result

| # | Mutant | Test | Result |
|---|---|---|---|
| 1 | Store.write skips the event | test_store.py | CAUGHT |
| 2 | read-then-write claim | test_claim_race.py | **FAIL: survives** |
| 3 | synchronous=OFF | test_crash_safety.sh | CAUGHT |
| 4 | plain file copy, no backup API | test_backup_restore.sh | CAUGHT |

Mutant 2 is caught by tests/hub/test_claim_window.py (#2129), which was made for it. This card does not fix it.

## 1. Event skipped

store.py: the `INSERT INTO event(...)` becomes `SELECT ?,?,?,?,?`.

```
$ run-mutation modules/hub/store.py \
    'INSERT INTO event(type, ...' \
    'SELECT ?,?,?,?,?' -- \
    python3 -I tests/hub/test_store.py
CAUGHT
  Ran 16 tests in 0.807s
  FAILED (failures=7)
```

## 2. Read-then-write claim

routes.py: the task state is read before the write lock (`self.s.read(...)`), and the check in the lock uses that old row (`t0["state"]`).

```
$ run-mutation modules/hub/routes.py \
    <read before lock> \
    <check old row> \
    -- python3 -I \
    tests/hub/test_claim_race.py
NOT CAUGHT
  Ran 3 tests in 102.063s
  OK
```

FAIL: this mutant survives the test the card names. The 1000 threads do not overlap in the small window between the read and the commit. Same finding as the Update of 2026-12-22 (#2122) in the exit report. The forced-window test catches it:

```
$ run-mutation <same mutant> -- \
    python3 -I \
    tests/hub/test_claim_window.py
CAUGHT
  Ran 1 test in 0.089s
  FAILED (failures=1)
```

## 3. synchronous=OFF

store.py: `PRAGMA synchronous=FULL` becomes `PRAGMA synchronous=OFF`.

```
$ run-mutation modules/hub/store.py \
    'PRAGMA synchronous=FULL' \
    'PRAGMA synchronous=OFF' -- \
    bash \
    tests/hub/test_crash_safety.sh
CAUGHT
  synchronous=0
  FAIL: synchronous is not FULL
```

## 4. Plain file copy

backup.py: `s.backup(d)` becomes a `shutil.copyfile(src, tmp)` of the database file alone.

```
$ run-mutation modules/hub/backup.py \
    's.backup(d)' <plain copy> -- \
    bash \
    tests/hub/test_backup_restore.sh
CAUGHT
  sqlite3.OperationalError:
    no such table
  FAIL: backup
```

The newest commits live in the -wal file, so the copy has no tables. A first try failed only on a missing `import shutil` (a wrong reason) and was redone with the import.

## 5. Claim race, 10 runs in a row

Unmutated tree. Load is /proc/loadavg (1, 5, 15 min) just before each run. The host has 2 CPUs and other workers were running, so load was high.

```
run load(1/5/15)      result  time
 1  4.73 5.33 4.64    OK   69.4s
 2  9.64 6.57 5.11    OK   64.1s
 3  9.82 7.20 5.43    OK   64.3s
 4 12.93 8.39 5.95    OK   63.8s
 5 14.57 9.45 6.46    OK   65.6s
 6 11.31 9.45 6.66    OK   60.5s
 7 12.75 10.04 7.03   OK   60.9s
 8 11.02 10.00 7.22   OK   59.7s
 9 12.15 10.43 7.54   OK   68.1s
10 24.46 13.36 8.69   OK   75.2s
```

Pass count: 10 of 10 (each "Ran 3 tests", OK). Times 59.7 to 75.2 s, median 64.7 s. That is over the plan's 30 s mark and near the 65 s that decision 0175 accepted; run 10 (75.2 s, load 24) is above it. The earlier 10 runs of #2122 took about 12 s at load 2 to 7, so the time follows the host load, not the code.
