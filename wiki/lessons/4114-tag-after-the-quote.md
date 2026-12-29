# Lesson: when a line holds several markers, pick the one next to the match, not the first on the line (#4114)
Topics: board-and-github testing
<!-- Index: Lesson: pick the tag after the quote, not the first on the line (#4114) -->

`re.search` returns the first match on a line. `tagged_entry()` in tools/check-claims used it to find a quote's `(evidence N)` tag, so a reply line with two claims sent the second claim to the first entry and the gate refused a true claim (wiki/rca/0046-claim-gate-wrong-entry.md, Follow-up).

- Pattern: split the line at the markers (`finditer`), and give each marker the text between the previous marker and itself.
- Gotcha: tests with one marker per line cannot see this; add a test with two markers on one line.
