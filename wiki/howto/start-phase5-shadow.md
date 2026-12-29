# Start the Phase 5 shadow runs (#2635)
<!-- Index: Shadow start runbook || manager steps, Phase 5 -->

Ordered steps for the manager to start the shadow runs of the rebuild's Phase 5 (#1728). Plan: [rebuild-phase-5](../plans/rebuild-phase-5.md). Units and env: modules/phase5/README.md ("First steps"). Switch: modules/cutover/README.md.

Order of pairs (plan, steps 6, 10, 14): `replies`, then `review`, then `builds`. Only one pair shadows at a time, so start the next pair only after the previous one is cut over (the plan starts `review` on day 2 and `builds` on day 5).

Every command is run as the manager account in the clone, with these variables (each block repeats the ones it uses):

```
cd ~/claude-setup
M=modules/phase5
T=tools
```

Marks: **[sudo]** needs root through the manager's admin step. **[manager]** the manager decides or acts. All others need neither.

## How each command was checked

- `tools/cutover`: usage line `cutover PAIR WORD | get PAIR | is-new PAIR` (`tools/cutover --help`); words `old shadow new retired` (`WORDS` in modules/cutover/cutover.py).
- `tools/shadow-report`: `--help` shows `pair` and the options used below.
- `tools/phase5-ready`: usage `replies|review|builds` (source, `main`); it prints `ok NAME` or `missing NAME: why`, exit 0 only if all ok.
- Installer: read in full: `install-phase5-units.sh` (board follower, env file; "No root" in its header). The five ticks are clock jobs in modules/clock/user-jobs-fast.d (`phase5-*`, #2641): nothing to install, they start with the cleanups clock.
- Tick switch: `tools/run-phase5-shadow-tick` exits 0 unless `cutover get replies` says shadow; `review_tick.py` and `planner_tick.py` do the same for their pair.

## Step 0: the hub runs [sudo]

The shadow ticks talk to the hub socket. Check it:

```
cd ~/claude-setup
T=tools
$T/phase5-ready replies
```

Expected: `ok hub-socket` and no `missing` line. If `hub-socket` is missing, the hub or its group is not set up: that is a root step (modules/hub/README.md, `install-hub.sh`, via the manager's admin step). Stop here until it is.

## Step 1: install units and env (no root)

```
cd ~/claude-setup
M=modules/phase5
bash $M/install-phase5-units.sh
```

The first script prints `wrote ...phase5-shadow.env` (or `kept existing`) and `installed board-follow`. The board follower is a fast-lane clock job, not a timer. Check:

```
systemctl --user list-timers \
  cleanups.timer
```

Expected: cleanups with a next run time. cleanups runs the phase5 clock jobs every minute; a tick acts only once its switch reads shadow.

## Step 1b: import the board, once (no root)

Run it once, before the first shadow start. It reads the board (read only), writes the hub, and only after a clean verify writes T0 to the follower's state file (`~/.local/state/claude-hub/board-follow.since`). If that file already exists it stops and changes nothing.

```
cd ~/claude-setup
T=tools
$T/import-board-to-hub --dry-run
$T/import-board-to-hub
```

Expected: the dry run prints `T0=... open_cards=N columns: ...` and `dry run: nothing written`. The real run ends with `done: T0 ... written to ...`, exit 0. On `MISMATCH` lines or exit 1 or 2 no state file is written: read the lines, fix the cause, run again (a repeat adds no tasks). Check: `test -f ~/.local/state/claude-hub/board-follow.since`. Tool: `tools/import-board-to-hub`; logic: modules/ingest/board_day1.py (#2681).

## Step 2: edit the env file [manager]

```
E=~/.config/claude-vps
${EDITOR:-vi} $E/phase5-shadow.env
```

Set the two `PLANNER_` lines for your board (the template says so). Fill `PHASE5_PR_REPO` (OWNER/NAME) and `PHASE5_MANAGER_LOGIN` (the owner login): the review tick exits 2 with one stderr line while either is empty (#3088). Uncomment `PHASE5_DRAFT_CMD` and set it to the full path of `tools/draft-shadow-reply`. Optional: `PHASE5_DRAFT_MAX` (default 1; set 2 to allow two drafts per tick, see wiki/howto/run-the-replies-shadow.md). Leave the other lines. The installer never overwrites this file; on a re-run it only appends template keys the file lacks (#3088), so re-run it after a template change.

## Step 3: go/no-go for the first pair

```
cd ~/claude-setup
T=tools
$T/phase5-ready replies
```

Expected: every line `ok`, exit 0 (`echo $?` prints 0). Fix any `missing` line first.

## Step 4: replies shadow [manager]

```
cd ~/claude-setup
T=tools
$T/cutover replies shadow
$T/cutover get replies
```

Expected: the second command prints `shadow`. Every flip is written to the hub journal. Nothing real is written in shadow.

Check it worked, after one or two 5 min ticks:

```
cd ~/claude-setup
T=tools
U=clock-shadow-tick-run
journalctl --user -u $U -o cat
$T/shadow-report replies
```

Expected: the journal shows `shadow tick: N new ledger rows`; the report prints counts per class. Gate: exit 0 only at 0 unsafe, 0 missing, 0 invalid, at least 20 items and 24 h, and at least 90% match (plan, "Gate to cut over"; the bar and floor are the report's defaults per pair, #3856). Read the report on #1728 before any flip to `new`.

## Step 5: review shadow (plan day 2) [manager]

Start it after step 4's pair is cut over (one pair at a time).

```
cd ~/claude-setup
T=tools
$T/phase5-ready review
$T/cutover review shadow
$T/shadow-report review
```

Expected: ready lines all `ok`; the report prints counts for `review`. `unsafe` is a hard stop. The gate's defaults here are 85% match and 72 h (#3856).

## Step 6: builds shadow (plan day 5) [manager]

The planner tick uses the same switch.

```
cd ~/claude-setup
T=tools
$T/phase5-ready builds
$T/cutover builds shadow
$T/shadow-report builds
```

Expected: ready all `ok`; the report prints counts for `builds`.

## Back out

```
cd ~/claude-setup
T=tools
$T/cutover replies old
```

Use the pair's name. The old parts act again on their next pass (1 to 2 min). Flipping to `new` is a later step (modules/cutover/README.md); it is not part of starting the shadow.
