# 0139: Manager cards live in their own repo
<!-- Index: 0139 Manager cards live in their own repo || own numbers; the router never sees them (#1420 B9) -- proposed -->

Topics: workers
Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/board:160); was proposed (2026-12-19, P0 #1420, phase B9 of [pipeline-rebuild-1420.md](../plans/pipeline-rebuild-1420.md))

## Context

The user on #1420 (2026-12-19): "divide the issue cards into worker cards and management cards, so the queues don't get mixed up" and "one issue numbering system for workers and one for managers? ... the labels are inconsistent and error prone".

Today one board repo holds both. The router tells them apart only by the `manager` label (tools/route-cards-to-workers, notes #343, #830), and since #1490 a card needs no worker-ok label to be routed. So a manager card filed without the label goes to a worker. That has happened before (#895).

## Options

1. Keep one repo, enforce the label (a check that refuses a card with neither label). Smaller change, but the queue is still one list, numbers are shared, and every tool that reads cards must filter right.
2. A GitHub Projects view per role over the same repo. Fixes what the user sees, not what the router reads.
3. A second, private, issues-only repo for manager cards. Own numbers; the router and card-writer read only the worker repo, so a routing mistake by label is impossible.

## Choice

Option 3. GitHub's docs name separate repositories as the way to keep work with different access or owners apart, and an issues-only repo as a pattern for it. GitLab's write-up prefers one project with scoped labels when teams share code; here the point is the opposite, a hard wall between two queues, which labels did not give us.

## Consequences

- `tools/board add --manager` files in the manager repo; the secretary, facts line and app read both repos.
- Open manager-labelled cards are moved once, each old number keeps a link to the new one.
- The `manager` label and the router's label skip stay until the move is done, then the skip is removed.
- Cross-links between the two repos are full `OWNER/REPO#N` refs.

## Sources

- [GitHub docs: planning and tracking work for your team or project](https://docs.github.com/en/issues/tracking-your-work-with-issues/learning-about-issues/planning-and-tracking-work-for-your-team-or-project)
- [GitLab blog: GitLab for multiple product teams](https://about.gitlab.com/blog/how-to-setup-gitlab-for-multiple-product-teams/)
- Reddit (r/ExperiencedDevs search, 2026-12-19): no thread on this question found.
