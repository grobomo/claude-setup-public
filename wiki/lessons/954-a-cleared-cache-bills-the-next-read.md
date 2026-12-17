# Lesson: clearing a cache on a write moves its cost to the next read; when the write returns the new object, patch the cache instead (#954)

- What happened: every GitHub write in the comms app empties the issue list cache (#86). Creating an issue is a write, and the app reloads the list right after it, so the user waited for the full paged read (~7 s) every time. The create also re-read the project labels on each tap.
- Fix: the create keeps a copy of the list from before the write, puts the new issue (the POST answer has the same shape as a list item) at the top, and refreshes in the background. Labels are cached 10 min; an unknown name reads GitHub once.
- Gotcha: the priority write after the create is a write too and empties the cache again, so the patch must run after the LAST write of the request.
- Check: `modules/comms-app/tests/test_new_issue_speed.py` counts gh calls per create and times the list read after it.
