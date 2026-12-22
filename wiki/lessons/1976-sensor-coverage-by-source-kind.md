# Lesson: count sensor coverage by exact source and kind, so the number can only be honest (#1976)
Topics: pain
<!-- Index: Lesson 1976: sensor coverage by source and kind || pain -->

Catalog RCA signals use source `rca.NNNN`, while live sensors (heal-user-manager) use their own tool name. Matching on kind alone would show false coverage (any `tool_crash` sender would "cover" two RCAs). Matching source and kind gives 32 of 32 uncovered today: the true Phase 3 gap. A sensor must emit the catalog source to count, and the baseline in tests/pain/sensor-coverage-baseline.txt is lowered in the same change.
