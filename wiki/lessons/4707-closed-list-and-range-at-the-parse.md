# Lesson: check a model's enum and range in code, refuse or drop what is off (#4707)
Topics: shell-and-scripts

A model reply is data: a number outside its range makes the whole reply untrusted (refuse, retry next run), but a word outside a closed list only loses that one field (drop it, keep the record). Keep the list in a config file next to the tool and put it in the prompt from the same file, so prompt and check cannot drift. Test both with a stub model that answers out of range.

Check: `python3 -I tests/test_score_user_messages.py`.
