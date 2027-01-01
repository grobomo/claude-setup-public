# How to run an assisted console session (#3518)
<!-- Index: Assisted console run: VPS B steps in run order, each with Check and Undo (#3518, pin of #1199) -->

The steps of one customer session on VPS B, in the order you run them. Code: [modules/console-runner](../../modules/console-runner/README.md). Steps 4, 6, 7 and 11 also have a `Send:` line (the message for the customer, as a quote block) and a `Where:` line (where it goes). Each step has a command block (steps 4 and 10 have two; at most 38 columns, so it fits a phone), a `Check:` line (what you see when it worked) and an `Undo:` line. A step that needs root or a real credential says "Needs a gsu run (the user)" and names its gsu steps file: the user runs that file in a gsu window, a worker never runs a root step or holds the credential, and the manager only reviews the PRs (decision 0294). The install is `wiki/queue/3512.steps`. The six steps files of the live run are `wiki/queue/dl-e1d9a3f2-1.steps` to `-6.steps` (one gsu run each; the board card number replaces `dl-e1d9a3f2` when the card is queued). Placeholders in angle brackets: never write a real address, key or credential on this page.

Run the scripts from `modules/console-runner` (installed copy: `/usr/local/lib/console-runner`).

### 1. Dry-run the install

```
CR_ROOT=$(mktemp -d) \
  sh install-console-runner.sh \
  --dry-run
```

Check: it prints the plan and exits 0; nothing is written.
Undo: nothing changed; remove the temp dir.

### 2. Install in a gsu window

```
sh install-console-runner.sh
```

Needs a gsu run (the user): `wiki/queue/3512.steps`. Why: root, only in a gsu window (wiki/howto/approval-queue-gsu.md), no arguments.
Check: `getent passwd console-runner` shows `/usr/sbin/nologin`; `/var/lib/console-runner` is `drwx------`.
Undo: `sh uninstall-console-runner.sh` in a gsu window (`--dry-run` lists what it removes).

### 2b. Install the provider profile

```
sh gsu-console-step.sh provider
```

It asks the profile name (not `fake-console`) and the absolute path of the checked private profile file (wiki/howto/console-provider-profile.md). It refuses a symlink or a file that is not a regular file, runs `check-console-provider` on a copy, and only then installs it root-owned, mode 0644, as `providers/NAME.json` under `/usr/local/lib/console-runner`.

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-1.steps` (first command line).
Check: it prints `provider installed: NAME`; `ls -l /usr/local/lib/console-runner/providers/NAME.json` shows `-rw-r--r-- root root`.
Undo: `rm /usr/local/lib/console-runner/providers/NAME.json` in a gsu window.

### 3. Take the credential

```
python3 -I credential_intake.py \
  intake --path <tmpfs-dir>/cred
```

`<tmpfs-dir>` is your own 0700 directory on tmpfs, made first with `mkdir -m 700 /dev/shm/cred-$USER`. Never `/dev/shm` itself: it is 1777, and the intake refuses a directory group or others can write.

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-1.steps`. Why: the user types the real credential, hidden, at the terminal; it is never in argv or env.
Check: the file exists, mode 0600; the log says it deletes in 7200 s.
Undo: step 12 (`credential_intake.py delete`) removes it.

### 4. Print the consent line

```
tools/render-consent no-billing
```

Check: the last line is `I accept terms no-billing vVERSION sha256:FIRST12`; the customer reads the page and sends exactly that line back.
Send: the consent page and this message.
> Please read the page (<consent-page-link>). If you agree, comment exactly this line on your setup issue: `<consent line>`
Where: the customer's private setup issue (<setup-issue-link>), never the public repo.
When the customer's reply arrives, record it (#3603):

```
tools/record-consent-acceptance \
  --profile no-billing \
  --issue <setup-issue-ref> \
  --log <private-dir>/consent.log \
  --from <customer-login>
```

The tool reads the setup issue's comments (gh api) and records only a comment by the customer's login whose trimmed text is exactly the consent line (#4740); a line you type yourself is not used.
Check: exit 0 and one new JSON line in the log (profile, version, full sha256, issue, plus the login, comment_id and created_at of the customer's comment); run again and it adds nothing. Exit 1 means no comment by that login is the line (wait, or check the login): nothing was written. Exit 2 means a near miss (the text found and expected are printed), an unreadable issue, or a refused log path (a symlink, or inside the repo): nothing was written.
Undo: take that customer's lines out of the private log (#3746): the dry run counts them, the second command deletes them, other issues' lines stay byte for byte. If the customer does not accept, stop here.

```
tools/forget-customer-records \
  --issue <setup-issue-ref> \
  --log <private-dir>/consent.log \
  --dry-run
tools/forget-customer-records \
  --issue <setup-issue-ref> \
  --log <private-dir>/consent.log
```

### 5. Run the survey

```
start-console-session.sh survey \
  --driver playwright \
  --provider providers/<name>.json \
  --profile no-billing \
  --accepted '<consent line>' \
  --server-id <ID> --ip <IP> \
  --hostname <HOST> --base <URL> \
  --credential <tmpfs-dir>/cred \
  --sign-in-user <login>
```

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-1.steps`. Why: root (one runuser call, one podman run). The survey only reads: the one typing it does is the sign-in with the step 3 file (#4143), then it waits for the customer's MFA approval; no MFA approval in time: exit 1.
Check: exit 0; the last line of `actions.jsonl` in the printed session dir is `session closed` (the line before it is `survey done`). Exit 2 with `session still open` on stderr means the console kept the old session: do not go on. Exit 2 means a wrong consent line: nothing was written.
Undo: remove the session dir (`rm -r` as root); a survey changed nothing at the provider.

### 6. Get the customer's survey ok line

```
python3 -I survey_summary.py \
  --survey <session> \
  --server-id <ID> --ip <IP> \
  --hostname <HOST>
```

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-2.steps`. Why: root reads the session dir (the runner makes it mode 0700).
Check: exit 0; it prints the target, the pages opened and, last, `survey ok ID HASH12` (HASH12 = first 12 characters of `hash` in the last log line). Exit 2 (a broken chain, or a log not ending in `survey done` and `session closed`) prints no ok line.
Send: the summary, then this message.
> The survey only looked, it changed nothing. Target: <target>. Pages opened: <pages>. If that is right, comment exactly this line on your setup issue: `<survey ok line>`
Where: the customer's private setup issue (<setup-issue-link>), never the public repo.
Undo: it only reads; if the answer differs, ask again; step 8 refuses a wrong line.

### 7. Print the change line

```
python3 -I run_change.py \
  --print-line --server-id <ID> \
  --pubkey-file <key.pub>
```

Check: one line (add this SSH key to the server).
Send: the change line, then this message.
> The one change we will make is: `<change line>`. If you approve exactly that line, comment it on your setup issue: `<change line>`
Where: the customer's private setup issue (<setup-issue-link>), never the public repo.
Undo: it only prints; nothing to undo.

### 8. Run the change

```
start-console-session.sh change \
  --driver playwright \
  --provider providers/<name>.json \
  --ip <IP> --hostname <HOST> \
  --base <URL> --server-id <ID> \
  --pubkey-file <key.pub> \
  --survey <session> \
  --survey-ok '<survey ok line>' \
  --approved '<change line>' \
  --credential <tmpfs-dir>/cred \
  --sign-in-user <login>
```

Before: take a fresh credential (step 3 again). The survey deleted the step 3 file when it stopped, and a kept file would sit on disk through the customer's wait. The steps file runs the intake first: type the credential again, hidden (#4858).
Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-3.steps`. Why: root, and the live credential from step 3 is in use.
Check: exit 0 and a last audit line that ends the change; exit 2 means a wrong line or survey: nothing clicked or typed.
Undo: the customer removes the key and the access by hand: [customer-undo-assisted-session.md](customer-undo-assisted-session.md).

### 9. Get the customer's change done line

```
python3 -I change_summary.py \
  --change <session> \
  --server-id <ID> --ip <IP> \
  --hostname <HOST>
```

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-3.steps`. Why: root reads the session dir (the runner makes it mode 0700).
Check: exit 0 (the log's last line is `session closed`); it prints the target, the approved change and, last, `change done ID HASH12` (HASH12 = first 12 characters of `hash` in the last log line). Send the customer that summary; they answer with that same line. Exit 2 (a broken chain, or a log not ending in `change done` then `session closed`, e.g. `session still open`) prints no done line.
Undo: it only reads; nothing to undo.

### 10. Fetch and check the log copy

```
../vps-builder/fetch-received-log.sh \
  <user@log-host> \
  /var/log/remote/<file> \
  <dir>/received.log
```

Fetch the console-runner lines of the received syslog off the log host (#3709): it prints `fetched N console-runner lines`; exit 2 means bad input, nothing written; exit 1 means ssh failed or no such line, no file.

```
python3 -I log_sender.py check \
  --local <session>/actions.jsonl \
  --received <dir>/received.log
```

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-4.steps` for the second block (`check-log`); the first block (the fetch) runs at the user's own terminal with their SSH key, no root. Why: root reads the session dir (the runner makes it mode 0700).
Check: exit 0 and one line with the count and the last hash; exit 1 names the first differing seq.
Undo: read only; nothing to undo.

### 11. Export the sessions for the customer

```
python3 -I export_session.py \
  --session <session> \
  --out <dir>/<session-name>.tar.gz
```

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-4.steps`. Why: root reads the session dir (the runner makes it mode 0700). Run it once for the survey session and once for the change session, then give the customer both files.
Check: exit 0 and the last stdout line is `export ok SHA256` (SHA256 = the sha256 of the archive); the customer checks the file against it. Exit 2 (a broken chain, a symlink, a missing shot or an `--out` that exists) writes no file.
Undo: remove the `--out` file; the session dir is never changed.
Send: both export files, then this message.
> Here are the two export files: <survey-file> (export ok <survey-sha256>) and <change-file> (export ok <change-sha256>). Check each file against its value: see <export-check-link> (customer-check-session-export.md). To change your provider password after the session, see <undo-link> (customer-undo-assisted-session.md).
Links: fill <export-check-link> and <undo-link> by the link rule of `wiki/howto/customer-setup-issue.md` (public repo, fixed commit, never `main`; open each in a signed-out browser first).
Where: the customer's private setup issue (<setup-issue-link>), never the public repo.

### 12. Delete the credential

```
python3 -I credential_intake.py \
  delete --path <tmpfs-dir>/cred
```

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-4.steps`. Why: the file belongs to the runner user, so root removes it.
Check: the file is gone and the log says it was deleted.
Undo: none; the user types a new credential (step 3) if it is needed again.

### 13. Run vps-builder on the server

Run from `modules/vps-builder`.

```
check-customer-inventory <inventory>
ansible-playbook -i <inventory> \
  site.yml --tags deploy_user \
  --check --diff
ansible-playbook -i <inventory> \
  site.yml --tags deploy_user
ansible-playbook -i <inventory> \
  site.yml --check --diff \
  -e ansible_user=deploy
ansible-playbook -i <inventory> \
  site.yml -e ansible_user=deploy \
  | tee <dir>/recap.txt
```

Needs the user (no root, no gsu): their own terminal, with their SSH key. Why: the SSH key that step 8 added, and the private inventory (`<inventory>`, in the private repo; never on this page). Run `check-customer-inventory` first (`modules/vps-builder/check-customer-inventory`): it refuses a customer inventory with fleet-only settings (`vps_remote_workers`, `vps_worker_ctl_pubkey_file`, `vps_claude_ro_pubkey_file`, `vps_heartbeat_repo`, or a host in `log_senders` or `log_receivers`); exit 2 names each host and setting, so fix the inventory and rerun. Then run the two `--tags deploy_user` lines as root (the inventory connects as root; this pass only makes the `deploy` account and its key, the first dry run, then the real run) and read each. Then run the full `--check --diff` line and read it, and the full real run: both set `-e ansible_user=deploy`, because the `vps_ssh_root_off` role refuses to run when connected as root (use your `vps_deploy_user` name if the inventory changes it from `deploy`).
Check: `customer inventory ok N hosts`; both passes (the `--tags deploy_user` pass as root, then the full run as `deploy`) end with `failed=0`; the dry runs change nothing and list what would change; the full real run ends with `failed=0` in the recap. The `tee` keeps that recap in `<dir>/recap.txt`, the file step 14 reads with `--recap`; keep it until step 14 has run.
Undo: the customer rebuilds the server at the provider (a fresh image); then redo from step 8.

### 14. Check that the run is done

Run from `modules/console-runner`.

```
python3 -I check_run_done.py \
  --survey <survey-session> \
  --change <change-session> \
  --recap <dir>/recap.txt \
  --credential <tmpfs-dir>/cred \
  --received <dir>/received.log
```

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-5.steps`. Why: root reads the session dirs (the runner makes them mode 0700). It only reads. `<survey-session>` and `<change-session>` are the session dirs of steps 5 and 8; `--recap` is the file step 13 wrote with `tee`; `--credential` is the path step 3 took and step 12 deleted; `--received` is the copy step 10 fetched.
Check: exit 0 and five lines, `ok survey`, `ok change`, `ok recap`, `ok credential`, `ok log copy`. Exit 1 prints `FAIL PART: why` for each part that is not done: fix that part (the step it names) and run this step again; exit 2 is a missing flag.
Undo: read only; nothing to undo.

### 15. Prune old session dirs

```
start-console-session.sh prune \
  --dry-run --profile <profile.json>
start-console-session.sh prune \
  --profile <profile.json>
```

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-5.steps`. Why: root (it removes dirs under `/var/lib/console-runner`). `<profile.json>` is the installed consent profile `/usr/local/lib/console-runner/wiki/legal/consent-profiles/NAME.json`, with the NAME that step 5 passes to `--profile` (`no-billing`). The gsu run does the `--dry-run` line first, prints the list, then asks you to type `yes` before the real prune; any other answer (including `no`) ends the run with nothing removed. Read the list before you answer; the profile's `retention_days` sets the age.
Check: the dry run names the session dirs older than `retention_days`; after the second run they are gone, newer ones stay.
Undo: none for a removed dir; the dry run is how you check first.
Daily: the clock job [console-runner-prune](../../modules/clock/jobs.d/console-runner-prune) (`modules/clock/jobs.d/console-runner-prune`) runs this prune once a day for each installed profile, so run the lines above only to check by hand.

### 16. Stop a running session

```
start-console-session.sh stop
start-console-session.sh stop \
  console-session-XXXXXX
```

Needs a gsu run (the user): `wiki/queue/dl-e1d9a3f2-6.steps`. Why: root. Each survey or change container is named `console-session-` plus the six characters after `session.` in the session dir name. The first line stops the one running session (`podman stop -t 5`: 5 s grace, then kill). With two running it stops none, lists them and exits 2: use the second line with a name from the list. A name outside `console-session-XXXXXX` is refused (exit 2).
Check: exit 0 and `stopped console-session-XXXXXX`; `no running session` (exit 1) means none was running.
Undo: none for a stopped run; start the survey or change again (steps 5 and 8 give a new session dir).

## Who runs what, and what each run prints (#4315)

- claude6 (a worker) plans the run and reads the output. It never runs a root step, never types a value and never holds the credential.
- The user runs each gsu steps file in a gsu window (wiki/howto/approval-queue-gsu.md), in this order, with the customer waits between them: file 1 (steps 2b, 3 and 5, after the customer's consent line came back), wait for the customer; file 2 (step 6), wait for the survey ok line and the change approval; file 3 (steps 8 and 9); the user's own fetch (step 10, first block); file 4 (steps 10 to 12); the vps-builder run (step 13, user's terminal); file 5 (steps 14 and 15). File 6 (step 16) only when a session must be stopped.
- Every file runs `modules/console-runner/gsu-console-step.sh MODE`. The target address, hostname, base URL, customer lines, key file path and login are typed at the root terminal when it asks, checked against a strict pattern and passed on as one argument each. They are never in a steps file or the repo. The credential is typed hidden by `credential_intake.py` (step 3) and never read or printed by the wrapper.
- What a run prints: the called script's own pass/fail lines (`session dir ...`, `survey ok ID HASH12`, `change done ID HASH12`, `export ok SHA256`, `ok survey` ... or `FAIL PART: why`) and nothing typed back: no credential, no value you typed, no page text. gsu keeps that output in the run log; the queue result goes on the card (`QUEUE-RESULT N ok` or `FAILED` with the failing output). claude6 reads the card note, copies the lines it needs for the next step (the session dir name, the ok line) into the next message to the user, and plans from them. A step that prints `FAIL` is fixed before the next file is run.

## Open

Nothing is open: every step has a script.
