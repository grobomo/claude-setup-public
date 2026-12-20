# Lesson: to read one card, query the issue's projectItems, not the whole board (#1339)

`board move` found its card by paging through every board item (and the archive when missing). That is fine for one call, but the secretary runs `board verify` about once a minute, so it made 2338 GraphQL calls in 3 hours and hit "API rate limit already exceeded" (#1339).

- Rule: when you need one item, ask for that item. `repository.issue(number).projectItems(includeArchived:true)` returns the card, its archive flag and its fields in one call; add `project{field(name:"Status")}` and the option ids come free too.
- Gotcha: an issue can sit on several projects. Match project number AND owner login, or you may move a card on someone else's board.
- Gotcha: a regex for rate-limit errors must match the primary wording ("API rate limit already exceeded") too, or callers keep calling at full speed.
- Check: a fake gh that logs each call, and a test that counts them (tests/test_board_find_direct.sh).

Topics: board-and-github
