# Lesson: a test must pin every state path the code reads, or it passes in CI and fails on a real host (#4590)
Topics: testing

The router reads `ROUTE_SECRETARY_DB` with a default under the live state dir, not under `STATE_DIR`. tests/test_route_cards_to_workers.sh set only `STATE_DIR`, so on a host with a real waiting reminder on card 6 it failed A1-A13, while CI (no DB) was green.

- Grep the code for every `env("...")` path default and export each one into the test temp dir.
- When CI is green and the local run is red, suspect host state before the change under test.
