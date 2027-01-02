# Lesson: pick a budget's worst case by the full estimate, not by one of its terms (#4966)
Topics: testing deploy-and-services
The clock budget is sum/4 + max, but the worst slot was picked by sum alone. One 600 s job alone in its slot was the real worst tick (100%) while the test printed 81%. When a cost formula has several terms, rank candidates with the whole formula, and warn at 90% so capacity is fixed before a PR fails.
