# Lesson: title similarity alone misses twin cards; add a shared file path plus key terms (#1641)
Topics: board
<!-- Index: Lesson: twin cards need shared path plus key terms (#1641) -->

Three cards for one bug scored 0.73 / 0.61 / 0.57 on the title ratio (threshold 0.8), so two workers built it twice. The same bug names the same file and the same few rare words, whatever the title wording. `board add` and `board lint` now share `likely_twin`: a shared tools/modules/tests path in the bodies AND >= 2 shared key title terms. Planned siblings (phase N, part of #N) are exempt. **Lesson:** when a fuzzy score misses real cases, add an independent exact signal (a shared path) and require both.
