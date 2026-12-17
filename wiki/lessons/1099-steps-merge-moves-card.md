# Lesson: a merged wiki/queue/N.steps must move card N to Pending approval in the merge path itself (#1099)

PR 840 (#1088) merged with 1088.steps but the merge path only ran `board verify`, so the card went to Verify. #749 had steps on main and sat outside the column too. approval-queue reads only "Pending approval", so the user never saw those gsu steps while the disk filled up (found by hand, #1099). A column is a view that something reads: if a file on main means "the user must approve this", the thing that merges it has to put the card where the reader looks.

Fix: tools/steps-to-pending --pr N runs after the merge in route-merge-green-prs and hand-merge-pr (after verify, so the move is the last word); `board lint` warns about any open card with steps on origin/main outside Pending approval (the safety net for merges that bypass both paths). Only open cards not already in Pending approval or Done are moved.

Check: `tools/steps-to-pending --scan` prints nothing when every open card with a steps file is in Pending approval.
