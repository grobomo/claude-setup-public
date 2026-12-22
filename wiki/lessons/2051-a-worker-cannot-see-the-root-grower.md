# Lesson: when the disk grows and a worker sees only a third of it, name what is capped and what is unseen, and hand over the read-only root command (#2051)
Topics: shell-and-scripts security
<!-- Index: Lesson: worker sees 8 of 24 GB; hand over the root measure (#2051) -->

Compare `du -x /` with `df` used first: here 8.4 of 24.7 GB were readable. Rule out the capped logs by measuring their rate twice (sudo.log +87 MB/h but rotated at 200M), then name the unmeasurable suspect with the reason (sudo-io: 90 day retention, decision 0080) and give the manager a short read-only plan, not a guess dressed as a fix.
