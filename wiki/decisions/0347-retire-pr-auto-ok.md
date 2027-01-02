# 0347: a retire PR gets the .ok from a deterministic check
<!-- Index: 0347 Retire PR auto OK (#4928) -->

Topics: workers testing
Status: accepted, 2027-01-01 (card #4928). Follows 0302 (non-self-guard protected paths need no hand review).

## Context
A retire PR only deletes applied wiki/queue/N.steps files and what reads them. It is a manager branch, so the merge sweep stays silent without a .ok and the manager ran approve-pr by hand (PR 4184).

## Options
1. Keep the hand step (a listing only, dl-a7bc7ada).
2. Let the retire-steps code call approve-pr after a deterministic check (chosen).
3. Drop the protected-path rule for wiki/queue (too wide).

## Choice
2. approve_retire_prs() in tools/approval-queue writes the .ok (through tools/approve-pr, same file, same trust boundary) only when all hold: the title starts "Retire applied gsu steps:"; every changed file is wiki/queue/N.steps or tests/test_queue_N_steps.sh of a card in the head name, a tools/local-tests.d/*.conf, or tests/hermetic-header-allowlist.txt; the diff has no added line (pure deletion, so no new command can sneak in); each card N has a "gsu batch: your steps passed" comment; CI is green at head. Any other file or added line: no .ok, the old hand path.
Retire PRs that edit wiki links (retire_wiki_links adds lines) also keep the hand path; that is the safe side.
