# Lesson: a report that must list every finding should call the checker's own function, not re-check a few fields (#1192)

The digest's read_guard looked at two fields of root-scan.json (visudo_ok, errors) and silently missed stale scans, bad sudoers entries, sbin entries and audit hits, which the security guard already reports through rootscan_problems. It also dropped an old scan with no line at all. The fix loads check-security-drift.py with importlib and uses that function, so a new finding kind shows up in the digest with no second edit.

Check: tests feed one scan fixture per kind and expect one guard line each; dropping one kind in the checker fails a test.
