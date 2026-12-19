# Lesson: a sweep with a fixed order and a fixed time limit starves the items at the end; rotate a saved cursor and stop on your own budget (#1430)
Topics: workers shell-and-scripts

On 12-18 the merge sweep walked 70 open PRs oldest-first under `timeout 300`; three runs in a row were killed around PR 1063-1110, so newer green PRs were never reached and could never self-merge. Speeding up each PR only moves the cliff.

- Save the last item handled (`merge-sweep.json` "cursor") and start the next run after it, wrapping. Every item is reached within ceil(N / per-run) runs, whatever N is.
- Put the items most likely to finish (an OK file for their head) first, and do not let them move the cursor, or the rotation skips items.
- Stop on your own budget (about 20 s before the outer kill) and log how far you got. A killed run loses its state; a clean stop saves it.
- A per-run item cap (`SWEEP_MAX_PRS`) makes the budget testable without sleeps.
