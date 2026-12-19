# Lesson: an audit check that cannot run must say "skip", never "pass" (#1298)
Topics: testing

The release audit needs the network (links, OSV). A offline run that printed "pass" would hide the very faults it exists to find. Each check returns pass, fail, waived or skip; only a real answer (404, an advisory) fails, and a network error skips. Test the audit on a seeded tree (one planted fault per check) plus a clean tree, so both "finds it" and "no false alarm" are proven.

Check: `bash tests/test_run_release_audit.sh`.
