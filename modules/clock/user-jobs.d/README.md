<!-- Index: clock/user-jobs.d README || user-account clock jobs, run by cleanups.timer (#2536) -->
# Clock user jobs

Jobs that need the claude account (its HOME, gh login, writable home) go here. Root jobs stay in [../jobs.d](../jobs.d/README.md): the root clock has no HOME for that account and a read-only home (ProtectSystem=strict), decision 0189.

`cleanups.timer` runs this dir: `run-cleanups.sh` has the job `clock-user-jobs` (every 900 s, 10 min timeout), which calls `jobs.py --run-due` with CLOCK_JOBS_DIR set to this dir and CLOCK_STATE_DIR to `~/.local/state/claude-setup/clock-user-jobs` (decision 0190, #2536). No 13th keep timer.

Format: the same as jobs.d (an executable NAME plus NAME.json with `every` and `timeout`). One tick here is one cleanups run of this job, so `every: 1` means each 15 min.

No hub answering: each pain is one stderr line (in the cleanups journal) and the run exits 0.

- `dry-run-reminder`: files a card for each ended dry run (`tools/dry-run-reminder due`), replacing its daily timer (#2539).
- `dry-run-reminder.json`: manifest, `{"at": "09:00", "timeout": 120}`: once a day, on the first run at or after 09:00, kill after 120 s.
- `clean-own-tmp`: deletes the claude user's old /tmp entries (`modules/system/maintenance/clean-own-tmp.sh`), replacing its timer and the cleanups job (#2545).
- `clean-own-tmp.json`: `{"at": "03:00", "timeout": 300}`: once a day from 03:00.
- `label-issue-types`: adds type labels to new issues (`label-issue-types.py`), replacing its hourly timer (#2526). Loads `~/.config/claude-setup/daily-reflection.env` when readable.
- `label-issue-types.json`: manifest, `{"every": 4, "timeout": 120}`: every 4th tick (about hourly), kill after 120 s.
- `finish-deploy-requests`: after a good apply run, moves request cards to Verify (`tools/finish-deploy-requests --latest`, under `flock -n`), replacing its 15-minute timer (#2529).
- `finish-deploy-requests.json`: manifest, `{"every": 1, "timeout": 60}`: every cleanups run (about 15 min, the 900 s job interval), kill after 60 s.
- `queue-ask`: stages the gsu plan and keeps one ask for the Pending approval cards (`run-queue-ask.sh`), replacing `queue-ask.timer` (#2528).
- `queue-ask.json`: manifest, `{"every": 1, "timeout": 240}`: every cleanups run (about 15 min, the 900 s job interval), kill after 240 s.
- `sweep-needs-you`: runs the needs-you sweep (`sweep-needs-you.py`), replacing its hourly timer (#2525, moved #2564). Loads `~/.config/claude-setup/comms-app.env` (COMMS_REPO) when readable.
- `sweep-needs-you.json`: manifest, `{"every": 4, "timeout": 120}`: every 4th tick (about hourly), kill after 120 s.
- `manager-reminders`: files due manager reminders (`tools/file-manager-reminders`), replacing its 10-minute timer (#2527, moved #2564). Runs offline with an empty config.
- `manager-reminders.json`: manifest, `{"every": 1, "timeout": 60}`: every cleanups run, kill after 60 s.

More jobs move here in later cards.
