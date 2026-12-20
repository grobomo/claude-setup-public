# Lesson: when a resolver returns "" for two different reasons, the caller must tell them apart, and a mutation that changes nothing shows it (#1701)
Topics: comms-app testing board-and-github

`board_repo.resolve_bare()` returns "" both when #N is in both repos (refuse) and when it is in neither (unknown). The comms app needs different answers: refuse the first (409), keep the old worker-repo read for the second (a closed card is not in the list). My first fallback re-tested "in both" with `and`; a mutation to `or` survived, because the two cases were already decided above it. The fix was one line: "" plus "seen in the manager repo" means both. A surviving mutation is often dead or redundant code, not a missing test.
