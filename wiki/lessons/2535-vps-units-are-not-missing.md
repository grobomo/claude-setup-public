# Lesson: a QA watch must read where a unit is meant to run before it calls the unit missing (#2535)
Topics: deploy-and-services testing

The QA note tool asked only "is this unit installed here?". Units that wiki/inventory/timers.tsv puts on the VPS (4th column, e.g. deadman-check and restore-preflight) are never installed on the main host, so every watch raised a false alarm. The tool now reads that column (read only) and marks the timer and its paired .service ok as "runs on the VPS (timers.tsv)". Main-host units still read "not installed here".

Check: tests/test_write_qa_notes.py test_vps_unit_ok_main_unit_flagged; changing the "vps" host compare makes it fail.
