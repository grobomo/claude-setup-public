# Lesson: build a test harness host-direct first and keep the container opt-in, because a worker account may have no podman (#1755)
Topics: testing workers

Context: card #1755 asked for a scenario harness in podman, but the worker account had no `podman` on PATH (the host package is not visible to every account), and the hub stub it runs against (#1754) was being built at the same time.

- Make the container an opt-in flag (`run-scenario --container`) and the default host-direct. A container path that CI cannot prove must never be the default, or an untested line blocks every PR.
- A scenario runner exits 77 with a "skip: reason" line when a part it needs (the stub) is not on the checkout yet. The test hook then passes while the part is missing and starts to enforce as soon as it lands.
- "No sleep" holds only if time moves by one function (`clock_advance` writes the clock file). Even the runner's wait for the socket uses an event wait, and a test greps the scenarios for the word.
- Prove the mutation without the real part: a 40-line throwaway stub in a temp dir (never committed, so there is no second stub) showed the scenario fails when expiry is mutated.
