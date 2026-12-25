# monitoring/leak-scan

Daily leak scan of every repo Claude owns (topic
`claude-created`, see wiki/inventory/projects.md). CI scans
each push; this catches what CI cannot: repos without the
workflow, other branches, and a scanner rule that improved
after the leak was pushed.

Per repo (kept as a mirror clone in
`~/.cache/claude-setup/leak-scan`, mode 700):
- every repo: gitleaks on the full history, all branches,
  with the repo's own `.gitleaksignore`.
- public repos: the deny-list scanner
  (`tools/scan-for-private-data.py`) on the HEAD tree.
  Private repos hold names by design, so they skip it.
- once per run: `tools/check-file-modes` (report only).

Output is locations and rule names, never the found values.
- Clean: silent ("clean" in the journal).
- Findings: one P1 board card ("Leak scan findings (P1)").
  The same findings the next day do not open a second card.
- New card: Haiku gives each finding a first look
  (likely-real, likely-false or unsure, and a short reason)
  and posts it as ONE comment "[L4 leak-scan]" on that card
  (#1109). Haiku sees only the report lines, has no tools,
  one turn, max $0.20; at most 100 findings are sent. No
  comment when the call fails, the answer does not parse,
  or STOP-ALL is set. A guess to sort by, not a verdict.

Old repos (not Claude's) are not scanned: they are
fingerprinted by `../repo-fingerprints` instead (#205).

## Parts

- `install-leak-scan.sh`: installs gitleaks, the env file and the timer.
- `scan-all-repos-for-leaks.py`: the daily scan of every repo.
- `tests/`: fake repos, scanners and board.

## First time

    sh install-leak-scan.sh OWNER

Installs the pinned gitleaks (same version and SHA-256 as
CI, decision 0021) to `~/.local/lib/claude-setup/`, writes
`~/.config/claude-setup/leak-scan.env`, enables the timer
and runs once.

## A finding

- Real secret: rotate it first, then remove it (history
  rewrite or new repo), then record an RCA.
- False positive: add its fingerprint to the repo's
  `.gitleaksignore` (history) or `tools/scan-allowlist.txt`
  (deny-list), with a comment saying why.
- Master log (#2924): each finding also writes one line,
  part `leak`, kind `leak.finding` (level 2, subject = repo);
  a failed scan writes `leak.scan_error` (level 3). Rules:
  `modules/pain/master-log-rules/leak.json`. Best effort: a
  missing `tools/master-log` changes no exit code.

## Reviewed history (accepted, not rewritten)
The deny-list checks HEAD only, so old commits are not
re-flagged. Known and accepted, by the user on #205:
- ssh-key-login-setup: commits before f3d2690 (tags v1-v7)
  hold the GitHub account name (LICENSE, clone URLs). It is
  public in the repo URL anyway; a rewrite would break old
  links. Do NOT put the name in `tools/scan-allowlist.txt`:
  it must stay denied everywhere else.

## By hand

    python3 -I scan-all-*.py OWNER

Exit 0 clean, 1 findings, 2 error.

## Tests

    sh tests/test_scan_all_repos.sh

Also `tests/test_leak_scan_master_log.sh` (master-log lines, #2924). Fake repos, scanners and board; no network.
