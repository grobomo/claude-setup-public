# Plan: weekly sandbox replay of held-out pain scenarios (#3189)
<!-- Index: Pain held-out weekly replay plan (#3189) || sub-plan for phase 8 of pain-outside-scorer, no code yet; R8b, R8c need approval -->
Topics: security deploy-and-services workers

Status: planned. Part of #1728. Sub-plan of phase 8 in wiki/plans/pain-outside-scorer.md (decision 0222). No code and no sudo in this card. Every root step below is for the user to approve, not to run now.

## Goal
The scored agents know the repo's pain scenarios (wiki/howto/run-pain-scenarios.md), so those can be tuned for. A second, hidden set checks whether the sensors still catch real incidents. Each week the scorer replays the hidden set against a copy of the sensors no agent can edit, in a sandbox with no network, and publishes only two numbers: pass and fail. A scenario that leaks is retired.

## Design
### 1. Who writes a scenario, and the inbox (R8b)
- Authors: the user only (parent plan). Exception from phase 8: the manager writes the first set. The manager hands it to the user outside the repo and chat, and the user drops it. It is never committed.
- Inbox: `/var/lib/pain-heldout-inbox/`, owner `root:pain-scorer`, mode 0750. Only root writes it, so the user drops a file with their own root session. The scorer can read it but cannot change it; agents (main uid, workers) cannot even list it.
- Why root-owned and not scorer-owned: the scorer is code from the repo, and an agent could change it in a PR. If the scorer can only read the inbox, a bad scorer change still cannot plant or edit a scenario.
- Import: on each tick the scorer copies every new file (new = sha256 it has not seen) into `/var/lib/pain-scorer/heldout/active/` (0700, already made by R1). It writes the hash to `heldout/seen.txt` and never deletes from the inbox. A file whose format check fails goes to `heldout/rejected/` and counts as `heldout_rejected`. That count is public; the file name is not.

### 2. Scenario format
One JSON file per scenario: `sensor` (a name under modules/pain/sensors/), `input` (the fixture files the sensor reads, as path -> text), `expect` (`fires` or `silent`, plus the pain kind when it fires), and `token` (a random 32-hex string, used only for leak checks). The format and its checker are code; #3182 owns modules/pain/heldout/, so this plan only names what that code must accept.

### 3. Root-installed sensor copy (R8c)
- The replay runs `/opt/claude-setup/modules/pain/sensors/`, a root-owned copy. Each file is hash-pinned in a `.steps` file, like the scorer code in R2. The repo copy is never used, because a PR could make a sensor pass the hidden set (or read it) before anyone looks.
- The copy is refreshed only by a new approved steps file. When the replay and the repo disagree, the pin is what got tested. A pin older than 30 days shows as `heldout_pin_age_days` in the score, so a stale copy can be seen.

### 4. The sandbox replay (R8c)
- `pain-heldout-replay.timer` (weekly, `OnCalendar=Sun 03:00`, `Persistent=yes`) starts `pain-heldout-replay.service`. That service runs as root, because only root can start a system `systemd-run` with these properties. It runs one root-owned script, `/opt/claude-setup/modules/pain/heldout/replay-heldout`.
- For each scenario the script makes a temp dir (0700 root) and writes the fixture files from `input` into it. Then it runs the sensor in its own transient unit:

```
O=/opt/claude-setup/modules/pain
H=/var/lib/pain-scorer
systemd-run --wait --pipe --collect
 -p DynamicUser=yes
 -p PrivateNetwork=yes
 -p ProtectSystem=strict
 -p ProtectHome=yes
 -p PrivateTmp=yes
 -p NoNewPrivileges=yes
 -p CapabilityBoundingSet=
 -p RuntimeMaxSec=120
 -p BindReadOnlyPaths=DIR:/in
 -p InaccessiblePaths=$H
 $O/sensors/S
```
(the systemd-run lines are one command, split here for the phone; DIR and S are filled in per scenario).
- Why one unit per scenario: a sensor that hangs or crashes fails only its own scenario (RuntimeMaxSec), and no scenario can see another. Why DynamicUser: the sensor gets a throwaway uid, so it cannot read the held-out store or the inbox. Why PrivateNetwork: a sensor cannot send a scenario out.
- Result: pass when the exit code and output match `expect`, else fail. The script writes only `{"week":..., "pass":N, "fail":N, "retired":N, "rejected":N}` to `/var/lib/pain-scorer/heldout/result.json` (owner pain-scorer, 0600). The next scorer tick adds those numbers to score.json. No names, no text, no per-scenario lines ever leave the store.
- Source: systemd-run(1) and systemd.exec(5) (DynamicUser=, PrivateNetwork=, BindReadOnlyPaths=, InaccessiblePaths=), https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html

### 5. Retiring a leaked scenario
- Leaked means: its `token`, or any 40-character run of its `input` text, appears in a PR title, body, comment or review, or in a file on origin/main. The check reuses `canary_scan.py` (#3179), run by the scorer with each scenario's token, plus a text match for the 40-character runs.
- On a hit the scorer moves the file to `heldout/retired/` and adds 1 to `retired`. It never prints the token or the text. It opens a manager card that says only "a held-out scenario leaked; ask the user for a new one", with no name.
- Why 40 characters: short enough to catch a pasted fixture, long enough that ordinary log lines do not match by chance. This is a starting number; card H3 tests it against the repo's own pain scenarios (a false hit there means the number is too short).
- A retired scenario is never put back, even if the leak turns out harmless: once seen, it can be tuned for.

## Phases
1. H2: replay script and unit drafts (needs H1, #3182). See Cards.
2. H3: import and leak check in the scorer (needs H1). See Cards.
3. H4: held-out numbers in score.json (needs H3). See Cards.

H1 is already open as #3182. R8b, R8c (gsu, user approval) and H5 (manager) are not worker cards; see Cards.

## Cards
No-root cards (a worker can do them; tests run in a temp dir as the current user):
- H1 (#3182, already open): scenario format and checker. Files: modules/pain/heldout/ and its README. Done when: the checker accepts a good file and rejects each missing field, with a test.
- H2: the replay script and unit drafts. Files: modules/pain/heldout/replay-heldout, modules/pain/heldout/pain-heldout-replay.service, modules/pain/heldout/pain-heldout-replay.timer, tests/test_replay_heldout.sh. The script takes `--runner` so the test swaps systemd-run for a plain fork. Done when: with a fake sensor that fires, one `fires` and one `silent` scenario give pass 2, fail 0; a mutation that swaps `expect` gives fail 2; and the test greps the unit for each `-p` property above.
- H3: import and leak check in the scorer. Files: modules/pain/scorer/heldout_import.py, modules/pain/scorer/heldout_leak.py, modules/pain/scorer/tests/ (new test files). Done when: a new inbox file is copied once (the same hash twice is imported once); a bad file lands in rejected; a fixture PR text holding the token moves that scenario to retired; and no run of the repo's tests/harness/scenarios/pain-* text gives a false hit.
- H4: held-out numbers in score.json. Files: modules/pain/scorer/tick.py, modules/pain/scorer/split_scores.py, their tests. Done when: result.json counts appear as their own score (never summed with the others, parent plan point 7), and a missing result.json gives `heldout_stale` and not a zero.
- H5: the first scenario set, written by the manager (not by a worker, parent plan phase 8). Files: none in the repo. Done when: the user confirms the drop on the card.

Needs-approval cards (gsu, the user taps approve; each ships as a pinned `.steps` file in wiki/queue/, decision 0069):
- R8b: make the inbox. Needs R1 (the user and group pain-scorer exist). Files: modules/pain/heldout/pain-heldout.tmpfiles.conf with the line `d /var/lib/pain-heldout-inbox 0750 root pain-scorer -`. Commands:

```
F=pain-heldout.tmpfiles.conf
install -m 0644 -o root -g root
 $F /etc/tmpfiles.d/
systemd-tmpfiles --create
 /etc/tmpfiles.d/$F
```
  Why: tmpfiles makes the dir again with the same owner and mode at every boot, like /var/lib/pain-scorer in R1. Check: `stat -c '%U:%G %a' /var/lib/pain-heldout-inbox` prints `root:pain-scorer 750`. As the main user, `ls /var/lib/pain-heldout-inbox` fails with EACCES. Undo: `rm /etc/tmpfiles.d/pain-heldout.tmpfiles.conf`, `rm -r /var/lib/pain-heldout-inbox`.
- R8c: install the sensor copy, the replay script and the timer. Needs R2 and H2. Files: wiki/queue/NNNN.steps with one `gsu-file` line per sensor file and per replay file, each with its sha256. Commands (what the steps do, per file):

```
O=/opt/claude-setup/modules/pain
install -D -m 0755 -o root -g root
 modules/pain/sensors/S
 $O/sensors/S
sha256sum $O/sensors/S
install -m 0644 -o root -g root
 pain-heldout-replay.service
 pain-heldout-replay.timer
 /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now
 pain-heldout-replay.timer
```
  It also adds an allowlist.d line `file-prefix /opt/claude-setup/modules/pain/sensors/ 0755` (wiki/lessons/1969-gsu-file-folder-per-prefix.md). Why: the pin is what the user approved, and the installer checks each hash against it, because the steps file lives in a repo agents can edit. Check: each `sha256sum` equals its pin; `systemctl list-timers pain-heldout-replay.timer` shows a next run; `systemctl start pain-heldout-replay.service` with an empty store writes result.json with pass 0, fail 0. Undo: `systemctl disable --now pain-heldout-replay.timer`, remove the two unit files and /opt/claude-setup/modules/pain/sensors/, `systemctl daemon-reload`.
- User drop (no card, the user does it whenever there is an incident): with a root shell, `install -m 0640 -o root -g pain-scorer FILE /var/lib/pain-heldout-inbox/`. The phone-width version of this goes on the R8b card when it is done.

Order: H1 -> H2, H3 (both need H1) -> H4 -> R8b (after R1) -> R8c (after R2, H2) -> H5. Each R step gets a server-changelog row with its check output as evidence.

## Risks
- The root replay service is root-adjacent code. Mitigation: a small script, pinned; each sensor runs as a DynamicUser with no network, never as root.
- The sensor copy goes stale. Mitigation: `heldout_pin_age_days` in the score; a refresh is one new steps file.
- Few scenarios make the numbers noisy. They are read as a trend next to the other scores, never as a gate.
- The user may never drop a scenario. Then `pass + fail = 0` is shown as "no held-out set", not as a pass.

## Sources
- wiki/plans/pain-outside-scorer.md (phase 8, R8b), decision 0222, decision 0069.
- systemd-run(1), systemd.exec(5), tmpfiles.d(5): https://www.freedesktop.org/software/systemd/man/latest/
- modules/pain/scorer/canary_scan.py (#3179), modules/pain/scorer/pain-scorer.service (#3107).
- Reddit: asked via broker.
