# RCA: a merged worker PR's split list had no owner (#4630)
<!-- Index: RCA: split list has no owner || fixed in #4630, part of #1728 -->

Found: 2026-12-31, planner draft dl-1e7e5244. Part of #1728.

## Symptom
Read from the code and two merged PRs, not from a live count:
- tools/route-start (worker prompt, the line "If the work does not fit one reviewable PR, do the first useful part and say in the PR how to split the rest") asks for a split list.
- PR 3734 (merged 2026-12-29) ends with "## Split for the rest (one PR each)" and 4 numbered lines. PR 3653 has "## Split (follow-up cards)" with the writers as one prose paragraph.
- No tool read either section: `grep -rni split tools/route-merge-green-prs` at main found only unrelated hits, and the sweep's only post-merge body reader was manager_step ("## Needs the manager", #911). The split parts stayed undone unless the manager re-read the merged PR by hand.

## 5 whys
1. Why were split parts lost? Nothing filed them as work after the merge.
2. Why nothing? The prompt asked for the list, but no reader was built with it; the "Needs the manager" reader (#911) was built for its own heading only.
3. Why did that not show? A merged PR leaves every view (board, alarms); its body is never read again.
4. Why no check? No test ties "the prompt asks for X in the PR body" to "a tool reads X".
5. Why did the system allow it? Prompt text and sweep code change in separate cards, with no rule that every requested PR-body section has a reader.

## Fix
tools/split_followups.py: after a merge, route-merge-green-prs manager_step (both merge paths and the batch train call it) sends each numbered line under a "## Split..." heading once to tools/delegate, with "(part of #CARD, split from PR URL)". State STATE_DIR/split-followups.json, keyed by PR, stops a second sweep from filing it again. Test: tests/test_merge_sweep_split_followups.sh.

Not done here: a prose split (PR 3653) files nothing. A later card can make the route-start wording ask for numbered lines (left alone here because open #4624 edits route-start).
