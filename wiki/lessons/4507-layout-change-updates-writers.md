# Lesson: when a data layout moves, update every tool that writes the old one in the same PR (#4507)
Topics: testing wiki-and-docs

A note in an RCA ("that card must update the tool") is not enforced. #4480 moved the pain rows and left tools/new-rca-page writing the old files, so its test went red on main. **Lesson:** grep for the old paths before merging a layout change.
