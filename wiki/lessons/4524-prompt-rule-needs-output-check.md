# Lesson: a prompt rule is advice; pair it with a code check on the model's answer (#4524)
Topics: comms-app testing
The #4155 quote rule lived only in the prompt and its test only checked that the text was in the prompt, so the model broke it a day later (RCA 0144). When the wrong answer has a visible shape (here: "I'll leave out" on a quoted update), check the answer in code and run one retry turn, as route_tags.promise_unsent does (#4240). Test with a replay of the real failed chat, not the prompt string.
