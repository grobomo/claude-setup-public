# Lesson: a machine poster listed "via-secretary" still needs a voice the gate exempts, or a refusal check (#2010)
Topics: general
<!-- Index: Lesson: via-secretary posters need the exempt voice or a refusal check (#2010) -->

The gsu watcher posted its fixed run note through `secretary say` without `--as "L4 service"`. The plan title "Approval queue: 4 card(s)" looked like a result claim, so the evidence gate (#1607) refused it every minute. `post_ok` treated the refusal as a glitch and retried, so `approval-queue after` never ran and passed cards stayed in Pending approval (#1850 had left such posters "not yet verified for refusals").

Check: for every poster in tests/claim-gate-posters.txt marked via-secretary, either it posts with the L4 service voice (then mark it exempt) or it treats a gate refusal as permanent. A retry loop on a text that never changes can never succeed.
