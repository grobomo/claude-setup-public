# major-digest

Twice a day (08:00 and 18:00 America/Chicago) one comment on a fixed
"Digest" issue lists the major events since the last digest: needs
you, outages, decisions, shipped. Routine items (worker PRs, merges,
card moves) are left out. Plan: wiki/plans/major-updates-digest.md
(#1147), card #1153.

- The tool `tools/post-major-digest` builds and posts it. `--dry-run` prints
  it and changes nothing.
- The file `tools/major_digest_rules.py` is the rule table (event kind -> major
  or routine). Phase 2 (Updates feed) imports it.
- A source that cannot be read shows as "could not read X".
- An empty window posts "Quiet: nothing major since HH:MM CT".
- Missed run (server down at 08:00): `Persistent=true` runs it at boot;
  the window starts at the last successful run, so nothing is lost.
- State: `~/.local/state/claude-setup/major-digest.json` (last run,
  last card columns), `major-digest-issue` (issue number),
  `major-digest-ok` (last success; the session-facts hook alarms when
  it is over 13 h old and the timer is enabled).

Parts:

- `install-major-digest.sh`: installs the timer and service for the digest.
- `tests/`: tests for the digest and its rules.

First-time steps: `sh install-major-digest.sh`, then check with
`tools/post-major-digest --dry-run`. Tests: `tests/`.
