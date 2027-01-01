# console-runner

Audited runner for a provider console (plan phase 2.3, decision
0109). Tested only against a fake console, no real provider.

First steps: `bash tests/test_console_runner.sh`.
Run order of a real session, with Check and Undo for each step: [assisted-console-run](../../wiki/howto/assisted-console-run.md) (#3518).

- `console_runner.py`: the safety core. Target lock, URL lock,
  deny list, approved-element check, hash-chained action log with
  masked screenshots, stop, credential time box. The log refuses a
  session dir that is a symlink or already holds a log (#3903).
  SIGTERM or SIGINT in `run_survey.py` or `run_change.py` logs
  "STOP: stopped by user", closes the session, exit 1 (#3749).
  Any stop (a deny, a signal, "survey done") deletes the credential
  file at once, not only at the time box (#1199 phase 4). Test: S1-S4.
- `fake_console.py`: fake provider with a target and two decoys. Its
  `/signin` page (#4003) has the Sign in button plus three decoy
  buttons; the right password gives an MFA wait that opens a session
  only when the test calls `approve_mfa()`.
- `sign_in.py` (#4040, phase 1 of #1199): types the credential file into the
  profile's sign-in form, clicks only its sign-in label, waits for the
  customer's MFA approval (timeout stops). Installed into the box code dir by
  `install-console-runner.sh` (#4095). `run_survey.py` calls it with
  `--credential` (#4143) and `run_change.py` (#4196).
- `run_survey.py` (#3454): one
  read-only survey session; refuses
  a wrong consent line (exit 2). Every audit line also goes to the
  syslog sink of `log_sender.py` (#3475).
  With `--credential PATH --sign-in-user NAME` (#4143) it signs in first
  (the profile's `sign_in` block; none: exit 2, no log); no MFA approval:
  exit 1. `survey_summary.py` accepts exactly that one sign-in block.
  Test: tests/test_console_survey.sh
- `providers/`: per-provider
  profiles (`fake-console.json`).
- `gsu-console-step.sh` (#4315; called as `gsu-console-step.sh MODE`): the one root wrapper every live-run gsu steps file (`wiki/queue/dl-e1d9a3f2-*.steps`) calls. Steps files hold plain words only, so it reads the target address, customer lines and login from the root terminal (pattern-checked, one argument each) and runs the installed script. Never reads or prints the credential. Mode `provider` (#4619) asks for a profile name (`fake-console` is refused) and the absolute path of a private profile file (a symlink or non-regular file is refused), copies it to a temp file, checks the copy with `tools/check-console-provider` and installs it as `providers/NAME.json` (0644, root), printing `provider installed: NAME`. The survey step passes no `--render-consent`: `run_survey.py` uses the renderer installed next to it (#4671). Test: `bash tests/test_assisted_console_run_roles.sh`.
- `survey_summary.py` (#3542): prints a survey session's target, page
  count and the line `survey ok ID HASH12` for the customer. Exit 2
  (no ok line) if the log chain is broken or does not end in
  `survey done` then `session closed` (the logout check). A log with
  no logout check is refused unless `--allow-unchecked-session` is
  given; then a line says the check was not done (#3768).
  A survey is read-only: a log with a `click ...` or `type into ...`
  line is refused too, even with a good chain and ending (#3961).
  Test: `bash tests/test_console_survey_summary.sh`.
- `export_session.py` (#3653): packs one session as one tar.gz
  (`--session DIR --out FILE`): actions.jsonl, the shots its lines
  name and SHA256SUMS; last line `export ok SHA256`. Exit 2, no file,
  on a broken chain, a symlink, an existing --out or an --out inside
  the repo tree (#3850). Test:
  `bash tests/test_console_export.sh`.
- `change_summary.py` (#3582): prints a change session's target, the
  approved change line and `change done ID HASH12` for the customer.
  Exit 2 (no done line) if the log chain is broken or does not end in
  `change done` then `session closed` (#3805). It accepts the one sign-in
  block of `run_survey.py` (`survey_summary.sign_in_block`, #4196) and still
  refuses any other extra click or typed field.
  Test: `bash tests/test_console_change_summary.sh`.
- `README.md`: this page.
- `tests/`: the module's own tests.

- `Containerfile`: the box (#1304). Base pinned by digest, never a
  tag; same reviewed AlmaLinux 10.3 image as the browser
  (wiki/inventory/dependencies.md).
- `install-console-runner.sh`: root install. Creates the system user
  `console-runner` (no login shell, no sudo, not in wheel) that owns
  only `/var/lib/console-runner` (0700), writes the pinned image to
  `/etc/console-runner/image.conf` and copies the code to
  `/usr/local/lib/console-runner`. Idempotent. Refuses (exit 1,
  nothing written) when any path it writes, or a parent, is a
  symlink. It also copies `run_survey.py` (#3454), `fake_console.py`,
  `pw_driver.py`, `log_sender.py` (#3475), `survey_summary.py`, `change_summary.py`,
  `credential_intake.py`, `export_session.py` (#3686), `check_run_done.py` (#3832), `sign_in.py` (#4095) (0644), `start-console-session.sh` (0755, #3592), `providers/`, `render-consent` and the consent profiles, so the
  installed copy can run a survey (#3465).
- `uninstall-console-runner.sh` (#3531): root uninstall, the undo of
  `install-console-runner.sh`. Removes `/var/lib/console-runner`,
  `/etc/console-runner`, `/usr/local/lib/console-runner`, the credential
  folder `/dev/shm/cred-console-runner` (#4653) and the user
  `console-runner`. Idempotent. Refuses (exit 1, nothing removed) on a
  symlink at any of those paths or a parent, or while a
  `console-session-*` container runs or that cannot be checked (stop
  it first: `start-console-session.sh stop`, #3962). `--dry-run` lists
  what it would remove and says when the real run would refuse. Run
  only in a gsu window. Test:
  `bash modules/console-runner/tests/test_uninstall_console_runner.sh`.
- `run_change.py` (#3480): one change session, add an SSH key. Runs
  only after a confirmed survey (`--survey DIR`, `--survey-ok 'survey ok
  ID HASH12'`, HASH12 = first 12 chars of the survey log's last hash) and
  one approved line (`--approved`, equal to what `--print-line` prints).
  Wrong line or survey: exit 2, nothing clicked, typed or written.
  After `change done` it stops, logs out and checks the old session,
  as `run_survey.py` does: the log ends `session closed` (exit 0) or
  `session still open` (exit 2, #3805).
  With `--credential PATH --sign-in-user NAME` (#4196) it signs in first,
  with the same rules as `run_survey.py` (both flags or neither; a
  provider file without `sign_in` or a refused credential file: exit 2, no
  log; no MFA approval: exit 1). Without them the run and log are as before.
  Test: `bash tests/test_console_change.sh`.
- `start-console-session.sh`: `survey|change [flags]` (#3496) runs one
  session: one runuser call for `console-runner` around one podman
  run of the pinned image, code mounted read-only, a new 0700 session
  dir as `--out`, and the host `/dev/log` socket mounted at `/dev/log`
  in the box (#3524; no socket: exit 1 before any call). `--credential PATH` (#4207) mounts that one file read-only at `/run/console-cred` and passes `--credential /run/console-cred`; a missing, symlink, non-regular, relative, repeated or `=` form exits 2 with no podman call. The host deletes the file. Exit 1 on a
  tag image or without root. `prune [--dry-run] --profile FILE`
  (#3549) removes `session.XXXXXX` dirs whose newest file is older
  than the profile's `retention_days` (no `retention_days`: exit 2,
  nothing removed; symlinks are never followed; no image, socket or
  podman needed). Each session container is named
  `console-session-SUFFIX` (the six characters after `session.` in its
  dir, #3750). `stop [NAME]` ends it (`podman stop -t 5` via runuser);
  with no name it needs exactly one running (none: exit 1; several:
  lists them, exit 2). Test:
  `bash tests/test_console_session_start.sh`.
- Outside this folder, the clock job `../clock/jobs.d/console-runner-prune` (#3714): clock job, once a day
  as root: runs `start-console-session.sh prune` for each consent
  profile under the install dir. The day stamp is written only when
  every prune succeeded. Test: `bash tests/test_console_session_start.sh`.
- Outside this folder, the script `../vps-builder/fetch-received-log.sh` (#3709): copies the
  console-runner lines of the received syslog from the log host
  (`TARGET REMOTE_FILE OUT`), for the `log_sender.py check` below.
  Other tags never reach OUT.
- `credential_intake.py`: practice credential intake (0600, tmpfs, refuses a directory group or others can write, deleted at 120 min or on stop). Test: `bash tests/test_console_credential_intake.sh`.
- `pw_driver.py` (#1295): the real browser driver. Playwright and
  headless chromium, a fresh incognito profile per session, no
  trace/video/HAR, downloads off, popups closed, and a network lock:
  any request not matching `net_allow` is aborted. Runner still does
  the target lock, URL lock and deny list before every action.
  Both runners pass it the profile's `logout_url` (#3983), so a real
  run logs out and ends in `session closed`; a profile without one
  logs `session check skipped`.
- `log_sender.py` (#1295): the sink. Each audit line goes to syslog
  (tag `console-runner`, local1); the existing rsyslog forwarding
  (wiki/plans/log-forwarding.md) carries it to the log host, where
  `lines_from_syslog()` + `verify_chain()` check the copy.
  `python3 -I log_sender.py check --local L --received R [--final HASH]`
  compares a session's `actions.jsonl` with the received syslog: exit 0
  and one line (count, last hash), exit 1 naming the first differing
  seq, exit 2 for a missing file. A received copy may hold
  several sessions (each chain restarts at seq 1): the check starts at
  the first received line equal to the session's first line and stops
  at the next seq-1 line; no such first line names seq 1 (#3559). It also verifies every hash and prev link of the local log, since two equal copies prove nothing if the chain itself is broken: a broken link exits 1 naming its seq, a line with no hash or prev exits 2 with one `check:` line (#3946). Test: `bash tests/test_console_log_check.sh`.
- `check_run_done.py` (#3832): the exit check of an assisted run (phase 2.4 of
  #1199). `python3 -I check_run_done.py --survey DIR --change DIR --recap FILE
  --credential PATH --received FILE` prints one line per part (survey, change,
  recap, credential, log copy), `ok PART: ...` or `FAIL PART: why` (change
  also fails when its log names another survey's hash, #3933). The survey
  and change logs must each end in their done line then `session closed`;
  a missing logout check fails (#3984). Exit 0 only
  when all are ok, else 1. Reads only. Test: `bash tests/test_console_run_done.sh`.

Tests live in the repo-level `tests/` folder (above) and in this module's `tests/` folder, which holds `test_install_console_runner.sh` (checks `install-console-runner.sh`) and `test_uninstall_console_runner.sh`. Driver test: `bash tests/test_console_runner_driver.sh`. Part A uses a
stand-in for Playwright and always runs. Part B runs the same checks
through the real Playwright and chromium and prints SKIP where they
are not installed. CI runs it for real (workflow console-runner-real,
#1501) with CONSOLE_RUNNER_CHANNEL=chrome (use the installed Chrome,
no Playwright download) and CONSOLE_RUNNER_REQUIRE_B=1 (a skip fails).
Unset, the driver launches Playwright's own chromium as before.

## Live view (off by default)

`pw_driver.py` can write live browser frames through
`modules/browsing/live_session.py` (live-view plan, phase 2, #3928):
set `CONSOLE_RUNNER_LIVE=1` (and optionally `CONSOLE_RUNNER_CARD=N`) and
each open, click and type writes `live.jpg` into one session folder; close()
marks `meta.json` ended and deletes `live.jpg` (a picture of the customer's page; an atexit hook does the same for a run that ends without close(), #4134). Typing into a password field, or a field whose name has token, key, secret or password, takes no frame and adds that field to a mask list; the next click() frames, and every frame from then on is shot with Playwright's `mask` over those fields, so a typed value is never in live.jpg. If the masked shot raises, no frame is written and it is never retried unmasked (#4152; test: `test_pw_driver_live_session.py`). A run killed with SIGKILL skips close() and the atexit hook; the next `live_session.start()` deletes its live.jpg (see modules/browsing/README.md). The mask covers the input box only, not a page that echoes the value into other text. Unset (or any other value) creates no folder.

Why off by default: this is the customer-facing session. A frame is a
picture of the customer's console page, and a picture cannot be masked
(0109), so nothing is streamed unless an operator asks for it. A failing
helper is swallowed and never breaks a run.

## First steps

1. Check without root: `CR_ROOT=$(mktemp -d) sh install-console-runner.sh --dry-run`
   (prints the plan, writes nothing).
2. Put the install on the approval queue as a gsu step (a separate
   step, not part of the PR that adds the script). Run it only in a
   gsu window, as root, with no arguments.
3. Check: `getent passwd console-runner` shows `/usr/sbin/nologin`;
   `ls -ld /var/lib/console-runner` shows `drwx------ console-runner`.
4. Images and server addresses are not in this repo: use placeholders
   like `<provider-host>` in any notes.
