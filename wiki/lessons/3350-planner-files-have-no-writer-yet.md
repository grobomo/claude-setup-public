# Lesson: when a card reads files no tool writes yet, write their row format into the reader's docs (#3350)
Topics: pain

Card 3350 named planner-ticks.jsonl, delegate.jsonl, route-adopted.jsonl and planner-pains.jsonl, but no tool in the repo writes them yet, so no format existed. The readers (the facts line, 2 sensors, 2 producers) fix the row shape in their header comments: `{"t": epoch, ...}` plus one field each, and ignore bad rows. The writers must match that shape. A missing file is unknown (producer exit 3, decision 0232), never clean.
