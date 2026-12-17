# Lesson: cap every linter run, and split test files past about 400 lines (#1048)

shellcheck's analysis cost grows faster than file size: 400 lines cost 110 MB, 800 lines 284 MB, a 1920-line test over 400 MB (and over 60 s). Three test files did this (test_serve_comms_app.sh, test_board.sh, test_route_cards_to_workers.sh) and filled the swap of a 2.4 GB server. Known upstream: koalaman/shellcheck issues 2579 and 2780 (big files, huge memory).

Fix: the big file keeps its setup and sources part files (`lib/*-parts/partN.sh`, same shell, same variables, header `# shellcheck shell=bash` and SC2154 off). Same 691 / 255 / 471 checks pass, each lint now under 110 MB. Guard: tools/shellcheck-all-shell-files lints one file at a time under tools/run-capped (address-space cap 300 MB, 60 s) and prints the peak; tools/run-local-tests fails with "shellcheck: FILE over N MB".

Gotchas:
- A comment line that starts "# shellcheck " is read as a directive, even in prose (SC1073). Reword it.
- The cap is address space (RLIMIT_AS), above RSS: a 273 MB RSS file tripped a 300 MB cap. Size the cap on that.
- Never `git stash -u` to compare with the old tree while a long test runs: your work is gone until it ends.

Check: `tools/shellcheck-all-shell-files | tail -3` shows the peak under the cap and "ok".
