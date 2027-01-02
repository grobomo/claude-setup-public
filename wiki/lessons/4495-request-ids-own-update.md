# Lesson: when a loop gains a second item, check every slot it writes (#4495)
Topics: comms-app

A single-value slot (`{"id": ""}`) was right for one ROUTE line and silently dropped ids when a reply carried three. Test the N=3 case, not just N=1.

Also: text the server adds must not share the field the model writes. Post it as its own server update, so the user can tell who said it.

Check: `python3 -I modules/comms-app/tests/test_request_ids_update.py`. Mutate it to keep only the last id and the three-id test fails (RCA 0149).
