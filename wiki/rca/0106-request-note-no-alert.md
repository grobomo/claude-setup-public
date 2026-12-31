# RCA: an old request note raised no pain (#4438)
<!-- Index: RCA: request note no alert || #4438, part of #1728 -->
Topics: comms-app testing

## Symptom
A receptionist request to the secretary stayed unanswered over 1 h and no pain row appeared. The user saw no alert for their requests (18:14 to 18:46 CST, 2026-12-30).

## Evidence
- (1) Notes: notes_chain.requests() builds one request item per secretary item in chat-watch.json, so each request has a note record.
- (2) Alerts: the clock job sticky-note-pain (#3943) read only notes_chain.notes() (questions). Requests were never looked at, so no pain row could exist for them. note_case_watch.overdue() (#4286) handled both kinds but nothing called it. I could not read the live pain rows or the note_case_watch log from a worker clone: this part is read from code only. Still open (#4459): the pain rows and the note_case_watch log for 18:14-18:46 CST live on the server; a worker cannot read them. The manager or main Claude must attach them, or this RCA does not show whether an alert fired.
- (3) Receiver: pain rows go to the pain responder and the manager wake (manager decision on the card). Never pushed to the user.

## Cause chain (5 whys)
1. No pain row: the job never saw requests.
2. Why: it called notes() directly with its own copy of the age limit and subject.
3. Why: #4286 added the request kind and overdue() but did not switch the job to them.
4. Why: the job test only had questions, so nothing failed.
5. Why: no test asked "does each kind of tracked item alarm".

## Fix
The job now calls notes_chain.items() and note_case_watch.raise_overdue(): one age limit, one subject rule (request-N, note-N), the age in the evidence. A missing notes file no longer ends the job early (requests can exist without notes; notes_chain.notes() returns an empty list when the file is missing, because _read_all checks os.path.exists itself). Test: modules/comms-app/tests/test_request_note_age_alert.py (61 min raises, 59 min and answered do not; the test dir has no notes file, so the missing-file case is covered, #4459).

## Prevention
The new test is in local-tests (tools/local-tests.d/request-note-age-alert.conf). Proof signal: for 3 days every request older than 1 h has a pain row.
