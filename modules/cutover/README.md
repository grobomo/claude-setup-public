# modules/cutover

<!-- Index: modules/cutover README || the per-pair old/new/shadow switch and the old-system retirement -->

The per-pair switch of the rebuild's Phase 5 (#1728, plan: wiki/plans/rebuild-phase-5.md, "The cut-over switch"). Each pair of roles (`replies`, `review`, `builds`, `board`) is one flat file, `$STATE/cutover/PAIR`, holding one word: `old`, `shadow`, `new` or `retired`. A missing, empty or unknown file reads as `old`, so a failure falls back to what worked before. The switch is a file, so it works while the hub is down. The command is `tools/cutover`.

## Files

- `cutover.py`: the code behind `tools/cutover`: read and write the word, `guard` (should an old part write or skip), and the hold release and re-hold of imported cards for the builds pair. Stdlib only.
- `retire-old-system.sh`: Phase 6 step 9. Run by the manager's admin step, not a worker: disables the old timers and the keep-working-on-stop hook once the gates pass. `--dry-run` checks the gates and changes nothing; `--undo` puts back only what it disabled.
- `retired-parts.txt`: per pair, the parts a delete PR removes (`PAIR NAME` lines), read by `tools/check-retired-pair`.
- `retire-timers.txt`: the list of old timer units `retire-old-system.sh` disables, one per line.

## Flip a pair, and undo it

1. Read the word: `tools/cutover get PAIR`.
2. Flip: `tools/cutover PAIR new` (the order of a pair is `shadow`, then `new`; `builds new` also starts a release pass that frees held cards, at most `CUTOVER_FREE_SLOTS`, default 0).
3. Undo: `tools/cutover PAIR old`. The old parts act again on their next pass (1 to 2 minutes), and work the new part held stays in the hub or in the old queues. `builds old` holds released cards again.
4. Retiring the old timers as a whole is undone with `retire-old-system.sh --undo USER`.

Every flip is written to the hub journal (a line goes to a local spool if the hub is down). A flip resets the pair's clean-day count.

## How a clean day is measured

`tools/phase5-measure --clean PAIR` reads the hub events and prints `clean` or `dirty` per 24 h window since the cut-over: no long-open pain case for the pair's roles, no break-glass tool use, no switch flip, no watchdog restart of a part the pair uses, and the pair's target met with data (a window with no samples for the pair metric is dirty: `no data: NAME`, #3308). Three clean days in a row finish the pair; a dirty day resets the count. `retire-old-system.sh` refuses to run until the builds pair has 3 clean days. Details: modules/phase5/README.md.

## Check it worked

- `tools/cutover get PAIR` prints the word you set.
- `tools/cutover is-new PAIR` exits 0 for `new` or `retired`.
- The `switch_flip` event shows in the hub journal.
- After a delete PR: `tools/check-retired-pair PAIR` prints each part still named in an installer list or still a file, and fails unless `$STATE/cutover/PAIR` is `retired`. Read-only. Scenario: `tests/harness/run-scenario retired-gone`.
- Tests: `bash tests/test_cutover_phase5_readme.sh` (this README names every file); the switch itself has its own tests under tests/.

## First steps

Nothing to install: `tools/cutover` runs the code here. Read a pair, then set it:

```
tools/cutover get builds
tools/cutover builds shadow
tools/cutover get builds
```

It worked if the last line prints `shadow`. Undo with `tools/cutover builds old`. Retiring the old timers is a manager admin step: try `modules/cutover/retire-old-system.sh --dry-run USER` first, it changes nothing.
