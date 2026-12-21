# Lesson: after a runbook only the sensor may say "fixed", never the script's exit code (#1785)
Topics: testing shell-and-scripts

A runbook that exits 0 only proves it ran; a runbook that exits 1 may still have fixed the cause. The pain verify step therefore ignores the exit code and asks the kind's sensor. The test with a failing runbook and a clearing sensor (case closes) plus the mutation "treat the sensor as always cleared" (two tests fail) pin this. Kill -9 mid-runbook is safe because every runbook is idempotent: hub tasks use an Idempotency-Key and files are written by temp file and rename.
