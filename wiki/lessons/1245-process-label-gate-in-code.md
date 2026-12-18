# Lesson: gate a model-chosen label in plain code, before and after the model call (#1245)

Topics: workers

L2 may suggest a process label, but the checks that matter (card author is the owner, no process label yet, name is a real `wiki/processes` file) run in code: before the call, so the model is not even shown the list for a worker-written card, and again inside the action after a fresh read of the card, so a race or a made-up name cannot add a label. Test the gates with fake cards and break each one on purpose (a mutation) to see a test fail.
