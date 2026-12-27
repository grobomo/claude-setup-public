# Lesson: put an unprovable guess on its own line, so a refused reply can be posted again without it (#3565)
Topics: comms-app testing

L2 wrote "Priority none -> P2 because I think WHY". The reason is a model guess that the evidence gate cannot check, and it sat inside the line that must be posted. With the guess on its own "I think: WHY." line, a reply the gate refuses is sent once more with only that line removed; a second refusal fails as before. Pattern: keep the facts and the opinion in separate parts, so the opinion can be dropped without rewriting the facts.

Test: a stub that refuses only a say containing "I think:" proves the retry; a stub that refuses every say proves there is just one retry.
