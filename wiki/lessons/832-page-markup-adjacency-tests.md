# Lesson: a new block in the todo page breaks the markup-adjacency assertions (#832)

Adding the "Scheduled tasks" section between the update toast and the Now list failed SR2 and CS2 in test_serve_comms_app.sh: they match the whole run of ids from the search bar to the list, so any new block in that run needs the same edit in both strings.

Check: run the full tests/test_serve_comms_app.sh after touching `PAGE`, not only the new test.
