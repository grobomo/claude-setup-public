# Lesson: a Stop rule must exempt any state that automation puts back, or it loops (#589)

During P0 #450 the Stop judge blocked 4 stops in a row: rule 06 (board-matches-work) asked the manager to clear #450 from Now, but `board sync-now` puts the active P0 card back in Now by design (#553). The manager could not comply, so every stop cost a turn.

Fix: `tools/board` marks that card's snapshot line with a `{p0-active}` tag (from STATE/P0, same reader as sync-now), and rule 06 names the tag as exception (4). The judge reads only the snapshot, so the fact it needs must be written there; a rule that says "the P0 card" without a mark would make the judge guess.

Two details that matter:
- `board list` output IS the snapshot file (wake-idle-claude.sh redirects it), so a warning printed to stdout there becomes a fake card line. The P0 reader is silent on that path.
- A tag derived from local state must be recomputed on every single-line update, not carried over from the old line, or it outlives the state (stale exemption after P0 ends).

Check: when adding a Stop rule that asks for a state change, list every timer or hook that writes that state; each one needs an exception the judge can see in its input files.
