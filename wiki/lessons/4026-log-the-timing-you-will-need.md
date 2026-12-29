# Lesson: log the timing fields of an LLM call when you build it, or a later slowness RCA has only guesses (#4026)
Topics: comms-app

The receptionist dropped the CLI JSON's duration_ms, duration_api_ms and num_turns after parsing, so RCA 0035 could not split tool rounds from startup or context. Keep them in the same log line as tokens and cost from day one; they cost nothing.
