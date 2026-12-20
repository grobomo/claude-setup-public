# Lesson: a filter on free-text Status words breaks when writers invent new words (#1447)
Topics: workers wiki-and-docs

On 2026-12-18 refill-backlog-from-plans took cards only from plans whose Status started "planned" or "building". Plans marked "reviewed" or "accepted" were skipped without a word, the backlog ran dry and the workers idled (#1443). A filter on words people type needs a closed list, and anything outside the list must be an error, not a silent skip.

Check: a plan with a Status word outside the known list is reported (tools/check-plan-phases.py today only knows "planned"/"building"; the unknown-word failure is the fix in #1443).
