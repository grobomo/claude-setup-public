# Standing work for idle workers (#953, part of #946)
<!-- Index: Standing work for idle workers (#953) || the list `tools/file-standing-card` files from -->

Recurring worker jobs. `tools/file-standing-card` files the first
due item as a Queued worker-ok card when a worker is starved. Each
item: a `## id` heading, a `cadence:` (`Nd` days or `Nh` hours), a
`title:` and a `Plan:` template (runs to the next heading). Edit the
list to add jobs; never put secrets or hostnames in it.

## ux-walk
- cadence: 7d
- title: UX walk of the todo app at 375 px
Plan: Walk every page of the todo app at 375 px width (see
wiki/ux-principles.md). For each page note what breaks (overflow,
tiny tap targets, jargon). Fix the small ones in this PR; file one
card per larger finding with "(part of THIS CARD)" in the title.

## flake-hunt
- cadence: 7d
- title: Flake hunt in CI history
Plan: List the CI runs of the last 7 days that failed and passed on
a re-run. Find the test behind each, show the cause, and fix or
quarantine it with a note. If none, say so in the PR and add nothing.

## review-follow-ups
- cadence: 7d
- title: Review follow-ups for merged PRs
Plan: Read the review comments of PRs merged in the last 7 days
(see #949). Each "do later" item with no card gets a card or a
fix in this PR. Cite the PR number for every item.

## stale-wiki
- cadence: 14d
- title: Stale wiki pages
Plan: Find wiki pages that name tools, files or cards that no
longer exist (grep each named path). Fix or delete them in one PR
and keep the wiki/README.md index right.

## dead-tools
- cadence: 14d
- title: Dead tools
Plan: List files in tools/ that no other file, timer or doc names.
For each, show the grep proof. Remove the dead ones in one PR, with
a decision record if any was a deliberate spare.
