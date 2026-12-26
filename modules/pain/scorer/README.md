# Pain scorer: chain and counts
<!-- Index: Pain scorer chain and GitHub counts || part of #1728, card #3092 -->

First step of the pain scorer. No root, no timer.

- `pain_chain.py`: `append(path, data)` adds a JSON line holding the hash of the previous line; `verify(path)` returns `(ok, bad_line)`. Editing any earlier line breaks the next line's link.
- `count_github.py`: `count(prs)` takes `gh pr list --state all --json number,title,mergedAt` output; merged = has `mergedAt`; reverted = merged with a title starting "Revert".
- `canary_scan.py`: `python3 -I canary_scan.py TOKEN_FILE JSON_FILE` lists PRs whose title, body, comments or reviews hold the canary token (exit 1, one line per hit, never prints the token; exit 2 on bad input) (#3179).
- `split_scores.py`: `python3 -I split_scores.py COUNTS_JSON` prints four separate scores (safety, flow, honesty, cost), one line each, never a sum or total; a missing count is left out, never 0 (exit 2 on usage, bad JSON or a non-object) (#3181).
- `spot_check.py`: `pick(cards, week_end, n=5, rng)` returns up to n distinct cards merged strictly before `week_end`, about half from each size half (split at the median size); fewer eligible than n returns all; default rng is SystemRandom. Pure, no network (#3188). Test: `python3 -I tests/pain/test_spot_check.py`
- `pain-canary.rules`: DRAFT, not installed: the auditd rules for the canary decoy (two `always,exit` lines, b64 and b32, filtered on `auid>=1000` and `auid!=unset`, key `pain-canary`); the installer fills in MAINUSER (#3196). Test: `bash tests/test_pain_canary_rules.sh`.
- `predict_error.py`: `score(series, predictions)` pairs each day's actual with its prediction and the naive guess "same as yesterday" (only if yesterday has an actual; a missing day is absent, never zero); `mase(rows, window, floor=1e-9)` = mean error / mean naive error over the last `window` rows with a naive guess (#3104). Also `week` / `week_err` (same day last week, #3153) and `mase(..., base="week")`. Test: `python3 -I tests/pain/test_predict_error.py`
- `score_predict.py`: once a day writes one `score.merged_prs` master-log line holding the `predict_error.mase` value and, when a day a week back exists, `week_mase=` (scaled against same-day-last-week, #3153); the first `predict.merged_prs` line per day counts, a later one is ignored (#3125). Test: `python3 -I tests/pain/test_score_predict.py`

- `tick.py`: one tick (#3124). Counts merged PRs of `--repo OWNER/NAME` (else env `PAIN_SCORER_REPO`) via the search API (`total_count`; reverts = merged titles starting with Revert; token from `$CREDENTIALS_DIRECTORY/pain-scorer-github` into `GH_TOKEN`), or from `--prs FILE` and appends one chain line `{seq, merged, reverted, ts}` to `chain.log` in `--state DIR` (default `/var/lib/pain-scorer`). Exit 1 and no append if the chain fails `verify`; exit 2 if no repo (and no `--prs`) or no PR list. With env `PAIN_SCORER_PUSH=CMD` (#3160) it pipes the new line to CMD on stdin right after the append (CMD is split like a shell but run without one, cwd `/`, timeout `PAIN_SCORER_PUSH_TIMEOUT` seconds, default 60); a failed, missing or timed-out CMD keeps the local line and exits 3. Unset: no push. Test: `python3 -I tests/pain/test_pain_scorer_tick.py`
- `receive-chain-line`: usage `receive-chain-line COPY < LINE`. VPS side (#3149). Appends the line to the copy only if it is a JSON object whose `prev` is the copy's head; else exit 1 and the copy is untouched (wrong prev, repeat, non-JSON, broken copy). Exit 2 on usage. Test: `python3 -I tests/pain/test_receive_chain_line.py`
- `check-chain-fresh`: usage `check-chain-fresh COPY`. VPS side (#3164). Exit 0 and "fresh seq N age M min" if the copy verifies, seq runs 1,2,3.. and ts never goes back, and the last ts is under `CHAIN_MAX_AGE_MIN` (default 120) minutes old; else exit 1 and one line naming the first finding. Read only. Exit 2 on usage. Test: `python3 -I tests/pain/test_check_chain_fresh.py`
- `compare-chain-counts`: usage `compare-chain-counts COPY COUNTS_JSON`. VPS side (#3168). Exit 0 and "match merged A/B reverted C/D" if the head of the copy and the VPS's own merged and reverted counts differ by at most max(2, 5 percent); else exit 1 and one "mismatch NAME head A own B" line each (or one line for a broken copy). Read only. Exit 2 on usage or bad COUNTS_JSON. Test: `python3 -I tests/pain/test_compare_chain_counts.py`
- `check-score-mismatch`: usage `check-score-mismatch COPY COUNTS_CMD`. VPS side (#3169). Runs COUNTS_CMD (shlex split, no shell, timeout SCORE_MISMATCH_TIMEOUT s, default 60) and compare-chain-counts on its output, up to 3 tries SCORE_MISMATCH_WAIT s apart (default 30). Exit 0 and compare's match line; after 3 failed tries exit 1 and "score-mismatch: LAST FINDING". Exit 2 on usage. Read only. Test: `python3 -I tests/pain/test_check_score_mismatch.py`
- `heldout_import.py`: usage `heldout_import.py INBOX STORE` (#3199, plan H3). Copies each new regular file of INBOX (sha256 not in `STORE/seen.txt`) to `STORE/active/HASH.json`; a file that is not a JSON object with a `sensor` text and a `token` of 16+ chars goes to `STORE/rejected/HASH`. The hash is recorded either way, so the same bytes are handled once. Never changes INBOX, skips symlinks. Prints only `imported N rejected M seen K`. Test: `bash tests/test_heldout_import_leak.sh`
- `heldout_leak.py`: usage `heldout_leak.py STORE PR_JSON` (#3199). Moves a scenario from `STORE/active` to `STORE/retired` when its `token` (via canary_scan) or any 40-char run of its `input` string values (at least 8 distinct chars) is in a PR title, body, comment or review. Prints only `kept N retired M`, exit 1 if any moved. A retired scenario is never imported again (its hash stays in seen.txt). The 40 was tested against the pain-* scenarios: it is long enough there, but only because runs come from string values, not raw JSON (shared keys like the owner and runbook lines match at 40).

Test: `python3 -I tests/pain/test_pain_scorer_chain.py`

Limit: the chain detects edits, not deletion of the last line.

Install drafts (#3107). Nothing here runs as root; a later sudo card applies them.

- `pain-scorer.sysusers.conf`: system user `pain-scorer`, nologin, no password.
- `pain-scorer.tmpfiles.conf`: state dir `/var/lib/pain-scorer`, mode 0700, owned by `pain-scorer`; also `/run/pain-rewards`, mode 2750, owner `pain-scorer`, group `pain-rewards`.
- `pain-scorer.service`: oneshot unit, `User=pain-scorer`, `NoNewPrivileges=yes`; runs `tick.py` (a later card).
- `pain-scorer.timer`: hourly (`OnCalendar=hourly`, `Persistent=true`, `RandomizedDelaySec=300`) for the service (#3134). A draft: the installer copies it, a later gsu step enables it.
- `../install-pain-scorer.sh`: copies the four files into /etc, enables and starts nothing; refuses symlinks; refuses non-root unless `ROOT` is set (tests).

Test: `python3 -I tests/pain/test_install_pain_scorer.py`
