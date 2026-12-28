# Lesson: group shadow mismatches by (old kind, new kind) before fixing; the biggest group is often one rule (#3857)
Topics: workers testing

The replies shadow had 62 mismatches in 12 kind pairs; one pair ("-" -> defer) held 30. A defer posts nothing, so "manager did nothing" agrees with it. Count pairs first, then fix the largest with one rule and one test per case.
