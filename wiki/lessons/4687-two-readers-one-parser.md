# Lesson: two readers of one text format must share one parser (#4687)
Topics: testing workers

The split's left-out check (#3569) and its map note (#3598) each had their own regex for Plan lines. One required "Card" before the key, the other did not. The planner writes "N. KEY: TITLE", so the check never fired and posted items were lost. A test in the old format hid it.

Check: write the test in the producer's real output format, and give both readers one function (plan_lines in tools/route-cards-to-workers).
