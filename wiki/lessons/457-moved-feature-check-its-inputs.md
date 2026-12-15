# Lesson: when a feature moves to a new input, check the new input carries everything the old one did (#457)

Card #457 removed the secretary's `focus` kind and moved its #427 ack (a `done` reply on a local item goes to the card named in its title) to the `p0` kind. The tests passed at once, because they set the titles by hand. But the app wrote focus titles as `Focus OWNER/NAME#N now` and p0 titles as `P0 #N: all hands`, without the repo. The #427 lesson ([427-local-item-needs-its-reply-target.md](427-local-item-needs-its-reply-target.md)) explains why the repo matters: the app's repo can differ from the secretary's default, so the ack would land on the wrong repo. Fix: the app writes `P0 OWNER/NAME#N: ...` too.

- When code is moved from one input to another, list what the old input carried (here: repo and number) and check the producer of the new input sends the same.
- Tests that build the input by hand cannot see this; a producer-side test (here AH4, AH9 in the app tests) must assert the new format.

Check: `grep -n 'p0_queue(f"P0' modules/comms-app/serve-comms-app.py` shows `{REPO}#` in both titles.
