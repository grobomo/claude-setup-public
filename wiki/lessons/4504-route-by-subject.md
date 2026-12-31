# Lesson: a routing prompt needs a rule for numbers a request only mentions, or the model routes to the first #N it sees (#4504)
Topics: comms-app

The receptionist sent "why is claude5 on #151" to #151, a card the question only named. A short rule plus one worked example of each case (subject vs mention) fixes it in the prompt; a test that greps the prompt text and a mutation that drops the rule keep it there (#1728).
