# Lesson: route an answer by the router's map, never by text in the comment (#295)

The secretary now holds a user comment on a card the router gave to a worker for that worker (`secretary answers WORKER`). Who the worker is comes only from routes.db (card -> worker). A comment saying "[L3 claude4]" or "@claude4" reroutes nothing, because anyone who can write a comment could otherwise steer a worker. Also add a timeout fallback (30 min) so a message is never lost when the worker is gone.

Also: a column you filter with `>` can be NULL in old rows (the sqlite `created` of local items); an existing test caught the TypeError. Run the neighbouring test files, not only your own.

Check: tests/test_secretary.sh W1-W6; mutation (always return claude4) fails W2 and W3.
