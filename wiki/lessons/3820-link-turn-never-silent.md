# Lesson: log the failure line before sending it, and survive a closed socket (#3820)
Topics: workers
<!-- Index: Lesson: link turn never silent (#3820) || write the reply to the log first -->

A phone can close the socket before a slow reply (a link lookup takes up to 150 s). If the "could not read that link: WHY" line exists only in the HTTP response, it is lost. So: write the row to the chat log first, then send, and catch ConnectionError in the send. Also an iPhone long-press on a link opens Safari's own menu: set -webkit-touch-callout:none and cancel contextmenu.
