# 0026: daily reflection comment refused (bare code fence)
<!-- Index: RCA 0026: daily reflection refused (bare code fence) -->

Found: 2026-12-15 deep review, card #629.

## Symptom
The 05:07 run of the daily reflection did not post. `secretary say`
refused: "the user runs no commands except gsu: type open new closed".
The comment was re-posted by hand on #223.

## Cause chain
1. Why refused? The #440 guard (`ask_rules.bad_commands`) treats
   lines in a bare ``` fence as commands when the first word is a
   command on PATH. The facts table has the header "type open new
   closed", and `open` and `new` are such words.
2. Why a bare fence? `collect-issue-facts.py` opened its table fences
   with plain ```. The guard is newer than the script (first failure
   12-15), so the script was never adapted.
3. Why did nobody notice? `post-daily-reflection.py` only wrote the
   refusal to the journal and exited 2.

## Fix
- Opening fences of the facts blocks are now ```text (not a shell
  info string, so not checked as commands).
- A refused or failed `say` now queues an alert item
  (`secretary add-local alert`), so the failure shows in the app.
- Tests: the facts markdown passes `bad_commands` with no findings
  (and the bare-fence variant is refused, so the test can fail); a
  refused say queues an alert. Mutations of both are caught.
- Other writers checked: run-daily-reflection.py and score-manager.py
  contain no fences. The Opus prompt output is patterns text; it is
  posted through the same guard, and a refusal now alerts.

## Lesson
[629-output-fences-need-info-string](../lessons/629-output-fences-need-info-string.md)
