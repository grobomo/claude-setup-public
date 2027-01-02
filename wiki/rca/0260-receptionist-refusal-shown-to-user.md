# RCA: a server refusal of a receptionist EDIT reached the user as a raw line (#5121)
<!-- Index: RCA: receptionist's refused EDIT shown to the user || #5121, follows #4248, manager card #5118 -->
Topics: comms-app

## Symptom
On 2027-01-01 at 20:25:43 CST the user asked in the receptionist chat "What does this mean at the end of your last message? > I did not change item 11443: the EDIT had no new text." At 20:26:22: "We should change that system so you see that note not me". 1 request (item 11443) stayed unedited until the user wrote again.

## Timeline
#4248 added EDIT/CANCEL lines; #4867 added REMIND lines. Both return one line per action, and serve-comms-app.py appended every line, refused or not, to the user's answer. On 2027-01-01 the receptionist wrote an EDIT with the new text missing; the refusal was shown to the user.

## Cause chain (5 whys)
1. The user saw a server line meant for the receptionist. 2. The server appended every edit_cancel.act and reminders.act result to the answer. 3. #4248 was designed as "tells the user why", so a refusal had no other path. 4. Nobody asked who can fix a refusal: only the receptionist can (resend the line), the user cannot. 5. The receptionist prompt did not say the EDIT text goes on the lines after the EDIT line, so an empty EDIT was easy to write.

## Why tests missed it
test_edit_cancel_routed.py checked that each refusal has a reason; it checked the line, not who reads it.

## Why nobody noticed sooner (missing alarm?)
The chat log row kept only the answer; refusals were not counted anywhere.

## Fix
refusal_retry.settle (#5121): refused lines go back to the receptionist once in the same turn (server note with each reason); the user sees the fixed result, the receptionist's own plain sentence, or one fallback sentence. The chat log row gains a `refused` field. The prompt says the EDIT text goes on the lines after it.

## Prevention
ux-principles: an agent's own errors go back to that agent, not the user.

## System that prevents it
Enforced by: modules/comms-app/tests/test_refusal_retry.py
Proof signal: 7 days after deploy: every chat row with a refused field shows no raw server refusal line ("I did not") in its answer.
Check: grep -q refusal_retry.settle modules/comms-app/serve-comms-app.py
