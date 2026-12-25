# Lesson: when loading an optional helper script as a module, catch SystemExit too, not only Exception (#2897)
Topics: testing python

A broken tool can call sys.exit() at import time; `except Exception` lets that SystemExit kill the caller (here, a clock job). The guard in modules/clock/jobs.py `_mlog` catches `(Exception, SystemExit)`, and tests/clock/test_jobs_master_log.py feeds it a tool that exits on load.
