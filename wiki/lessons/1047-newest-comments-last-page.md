# Lesson: GitHub lists issue comments oldest first with no sort option, so read the last page (#1047)

To get the newest N comments of one issue, read the issue's `comments` count, compute the last page (`ceil(count/per_page)`), and read that page, plus the one before it when the last is short. Reading page 1 shows the oldest, and the repo-wide comments list is crowded out by other issues. Source: GitHub REST docs, "List issue comments" (only `since`, `per_page`, `page`).

**Lesson:** when an API has no sort, find the count first, then jump to the end.
