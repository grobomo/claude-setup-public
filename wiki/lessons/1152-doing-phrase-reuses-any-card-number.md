# Lesson: any "#N" inside a tools/doing phrase picks card N, even mid-sentence (#1152)

The task line for new manager work said "... (from #1147)". tools/doing took #1147 as the card, and the task-line hook then blocked the work because #1147 sat in Waiting on user. A phrase for a new card must not contain another card's number; name the source card in the card body instead.

Check: before `tools/doing "PHRASE"`, grep the phrase for `#[0-9]`; only the card you are working on may appear.
