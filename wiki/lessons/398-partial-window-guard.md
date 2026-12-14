# Lesson: when you add an older message to a "newest N" window, first check the window holds all its replies (#398)

The comms list decides "Needs you" from the repo's 100 newest comments (one API call). #398 adds a by-claude card's body as Claude's oldest message, so a fresh card asking in its body gets the dot. Gotcha: on an older card some replies may have fallen out of the 100-comment window. Appending the body to that partial list would revive a question the user answered long ago. Fix: only add the body when the issue's `comments` count (from the issue list, already fetched) equals the number of its comments in the window; otherwise keep the old behaviour (comments only).

Also: the body needs no extra API call. The open-issue list already carries `body`, `labels` and `comments`, so the two parallel reads stay two; the join happens after both return.

Check: a fixture card with a body ask and `comments: 2` but no comments in the window must get no dot; drop the count guard and the test must fail.
