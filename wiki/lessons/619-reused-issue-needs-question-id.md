# Lesson: a "no re-ask" guard keyed on issue + buttons breaks a reused issue; key it on the question's identity (#619)

The #420 guard refused an ask when the same buttons were already asked and answered on the same issue. That is right for a one-question card. The "Approval queue" issue is different: it is a channel that gets a new ask per batch, always with the same buttons (`gsu done|hold`). After the user's first answer, every later batch was refused, so approvals stopped. The batch ask already carried its own identity (`<!-- queue-ask:HASH -->`, a hash of the card set), so the fix compares that hash: a different hash is a new question, the same hash is still a re-ask.

Side gotcha: test scripts that share one fake DB reuse issue numbers by accident. New cases on #90/#91 broke later tests that used the same numbers; using the card number (#619) as the test issue avoided it.

Check: when a dedupe rule compares "same place + same marker", ask whether any place is reused for many questions, and what field identifies one question there.

Source: card #619 and the #420 guard in `tools/secretary` (`no_reask`, `QUEUE_HASH`); command output of `bash tests/test_secretary_say.sh` on 2026-12-15: "PASS  RQ1 answered batch, new queue-ask hash: allowed (#619)", RQ2 and RQ3 PASS, "passed 111, failed 0".
