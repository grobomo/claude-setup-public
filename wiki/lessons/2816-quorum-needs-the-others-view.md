# Lesson: a quorum needs each node's view carried to the others, and a broken node's own target is still a true alert (#2816)
Topics: testing deploy-and-services

- A node only knows when it last heard each peer, not what the peers saw. For "most nodes agree X is down" the view has to travel: here each beat carries the sender's late list (`beat AT late=b,c`), so no new network call is needed.
- Only a fresh beat counts as a vote. A node with a broken network sends no fresh beats, so its "everyone is late" view never reaches a majority.
- First test draft expected zero alerts when node a's network broke. Wrong: b and c truly cannot reach a, so one alert about a is right. The goal is no FALSE alerts (about b or c), not silence.
- Protocol changes need a rollout rule: an older receiver refuses the longer line, so the new field is sent only when the setting is on, on all nodes together.
