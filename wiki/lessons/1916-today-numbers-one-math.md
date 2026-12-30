# Lesson: show a daily number from the one tool that owns the math, cut at the user's midnight (#1916)
Topics: comms-app

The Today row reuses report-card-flow's flow_data with a fractional days value (since local midnight), so the phone and the manager report cannot drift apart. Merged PRs come from git log on the first-parent line of main (squash merges: one commit = one PR). Gotcha: a UTC day is the wrong day for a Chicago user; test the clock with a time just after UTC midnight.
Kept from DORA's four keys (dora.dev, from memory, not re-read): throughput (merged PRs) and rework (a failure-rate proxy). Dropped: lead time and recovery time (already in the Flow panel; too long for one phone line). Reddit: asked via broker.
