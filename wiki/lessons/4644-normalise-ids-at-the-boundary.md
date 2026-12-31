# Lesson: normalise ids where foreign data enters, and test with its real shape (#4644)
Topics: testing workers

Remote worker-ctl rows name a card run "4317"; local logs say "route-4317". tools/measure-worker-busy matched only the local form, in two places, so remote P0 work counted as 0% (RCA 0157). Fix pattern: one converter at the input boundary (run_id) and one parser (card_of), so later code sees one form. Test pattern: a fixture for remote input copies a live remote row, not the local shape the code expects.
