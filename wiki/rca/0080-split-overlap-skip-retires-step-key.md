# RCA: a split overlap skip used up a p0 step claim (#4247)
<!-- Index: RCA: split overlap skip retired step keys || #4247, part of #4202 -->
Topics: workers

## Symptom
A split run handed step key dl-0ea049ca skipped it because open work (#4191, #4174, #4168) already changed the same files, and filed no card. Its claim count went to 2 (P0_STEP_MAX_CLAIMS default 2), so the key was retired with no card. By 2026-12-30 03:18 CST 77 keys sat at count 2 or more (dl-0b8bc81c, the delegate for this fix, among them) and three workers stood by with nothing startable.

## Cause chain (5 whys)
1. Why retired? `pick` in modules/runner/p0_step.py adds 1 to CLAIMS.counts the moment it hands a key out; a key at MAX is skipped for good.
2. Why does a deliberate skip count? The count is written at pick time, before the run's result exists; nothing reads the result back except "Step key done" (#3761), which closes the key. A skip had no line of its own.
3. Why no line? The prompt (tools/route-start P0_STEP_LINE) offered two exits only: build it, or "file no card and give the reason". An overlap skip fell in the second, which looks the same as "cannot be built".
4. Why was the count meant that way? #3735 added it to stop a key that no split can turn into a card from looping forever. It assumed every empty claim is a failure.
5. Why did 77 retired keys go unseen? RETIRED-KEY (dl-f956ce9d) raises one alarm row per key, but a retirement has no automatic way back, so the alarms piled up with no actor: the fix's own key was retired too.

## Why nothing caught it
Tests cover pick, free and retirement, but no test fed a split result back to the counts. No check compares "retired keys" with "keys open work names".

## Fix (#4247)
- New result line `Step key skipped: KEY (#N #M)`; the prompt tells split runs to use it on file overlap.
- tools/route-cards-to-workers `split_key_skipped` passes it with the open card numbers to `p0_step.py hold`: count - 1, key held out of pick until none of those cards is open. Every split result also prunes holds of closed cards.
- A skip naming no open card is ignored, so it still counts (the #3735 loop guard stays).
- `p0_step.py reset` one-shot: retired keys no open card title, feed row or main commit names go back to count 0.
