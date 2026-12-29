# 0041: sudo.log fills root: one subcommand (grep) writes 97% of it
<!-- Index: RCA 0041: sudo.log grows 1.27 GB/h, 97% grep subcommand records; rotate 7 keeps 7 h || log_subcmds logs every exec; caller named: test_no_orphan_tests.sh (#4091) -->

Found: #2740 (measurement), card #4069. Evidence below is from the card text and wiki/plans/disk-under-70.md; the root-only summary was not readable by the worker (no sudo).

## Symptom
/var/log/sudo.log reached 1.5 GB (plan disk-under-70). Growth is about 1.27 GB/h; 97% of the bytes are `/bin/grep` records. `rotate 7` at 200M therefore keeps about 7 h of the decision 0040 audit, while the user wants 90 days.

## Cause chain
1. Why does the log grow? Worker accounts run under `log_subcmds` (decision 0040): sudo writes one record for every program a worker session starts, with its full argv, about 40 lines a second (plan).
2. Why is grep 97% of the bytes? Some caller runs grep with a very long argv (thousands of file names, or a long pattern list). The record carries the whole argv, so a few such calls outweigh all else. The earlier summary showed program, PWD and argv bands but not WHO started it.
3. Why was the caller unknown? The log has no parent field. Until this change the summary could not group by the process that ran the grep.
4. Why did nothing warn? Rotation was sized once (#721) and never re-checked against the write rate (lesson 2740).

## Fix in this PR (part 1)
summarize-sudo-log.sh now also prints, for the top 3 programs, the top 10 pairs of (parent program, argv length band) by bytes. Parent is approximate: the last earlier record with another program. Still no arguments, only program paths and sizes. tests/test_summarize_sudo_log_group.sh checks it on a fixture and that no argument value leaks.

## Caller named (part 2, #4091)
tests/test_no_orphan_tests.sh ran `grep -qF "$t" $lists` once per test file, where `$lists` was every tools/local-tests.d/*.conf path (1094 files). Measured here: 1396 grep calls of 53600 bytes of argv each, about 74 MB of sudo.log per run; at about 17 runs/h that is about 1.27 GB/h, the whole growth above. It runs in every pre-push hook, so every worker push added one. / reached full at 06:27 CST (#4075).
Fix: the guard reads each list and each top-level test once with bash builtins (`$(<file)`) and matches with `[[ ]]`, which start no program. Now 2 execs per run, none over 4096 bytes (tests/test_no_orphan_tests_argv.sh). Output unchanged on main.
Other hits from a static search of tests/ and tools/ (none fixed here):
- tests/test_pain_tests_mapped.sh:21: same pattern, `grep ... "$root"/tools/local-tests.d/*.conf` once per tests/pain test (absolute paths, so even more argv per call).
- tests/test_conf_paths_exist.sh:10: one `git ls-files` per conf line (small argv, but one log record each, thousands per run).
- tests/test_steps_tool_names.sh:16 and tests/test_retire_list_verdict_source.sh:11: one grep over an expanded list, but once per run, not per item: small.

## Next (needs root, not a worker)
Ask the user's gsu run to refresh /var/log/claude-disk/sudo-log-summary.txt, read the new section, name the caller(s), then change them (option A) in a follow-up PR. Static search of tools/ and modules/ for grep with expanded file lists found no obvious caller; the likely source is a command run inside worker sessions (a hook or a Claude Bash call), which the data will show.

## Options (research, rule 7)
- A. Fix the caller so grep gets a short argv (a file list on stdin or `git grep`, `-r` on a folder). No sudoers change, no loss of audit. Best long term: removes the cause. Chosen.
- B. Exclude /bin/grep from `log_subcmds` (sudoers `!log_subcmds` for a command rule). Cheap, but a blind spot in the audit of decision 0040. Needs the user's yes.
- C. Cut argv in the log. sudo has no such option: `loglinelen` only wraps lines (sudoers(5)).
- D. Raise rotation to 90 days. About 3 TB at this rate: no.
- E. Compress and keep (gzip 11x, plan disk-under-70): still about 270 GB for 90 days at this rate: only after A.
Community opinion: Reddit could not be checked (no access); not asked, since the choice follows from the numbers above.
