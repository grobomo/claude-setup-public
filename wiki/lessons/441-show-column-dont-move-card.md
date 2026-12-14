# Lesson: when a label can lie, show the fact next to it, do not move things (#441)

A status line named #319 but the card sat in Waiting on user, so the app looked wrong. Moving the card would have broken the Waiting and Verify columns. The fix is to read the board's own column (board(raw=True), without the Now rule that rewrites it) and print it in the line.

Gotcha: board() applies now_override, which turns any card named by a fresh task line into Now. Use the raw view when you need the real column.

Check: modules/comms-app/tests/test_serve_comms_app.sh CS9-CS12; changing the column check to `if False` fails CS9 and CS10.
