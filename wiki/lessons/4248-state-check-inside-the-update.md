# Lesson: put the state check inside the UPDATE, not only before it (#4248)
Topics: comms-app

An EDIT/CANCEL reads the item status, then writes. The manager can take the item between the two. So the UPDATE says `WHERE status='waiting'` and the code checks `rowcount`. Check: edit_cancel.act, and the mutation that drops the waiting test fails the refusal tests.
