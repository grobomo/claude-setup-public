# Lesson: give the worker a marker for every legitimate way to end, or the checker calls it a failure (#333)

The router judged a finished worker by two things: a PR, or a last message starting with "FLAG:". Everything else was "ended without a PR" and counted as a failure. On 2026-12-14, 4 of 7 such failures were not failures: the card was already done, only the user could answer, or the card touched protected files only. The workers had no words for those endings, so they wrote a normal summary and were punished for it.

When a checker sorts outcomes, list the real outcomes first (here from the failure notes of one night), give each a fixed marker in the prompt, and teach the checker each marker. Match markers longest first ("FLAG USER:" before "FLAG:") and forgive harmless formatting (an LLM may write "**FLAG:**").

A skip that removes a label needs a way back: the router remembers which merged PRs it already flagged, so a re-labelled card starts instead of being skipped forever.

Check: one test per ending that runs the full path and asserts no failure count (tests X1-X8 in tests/test_route_cards_to_workers.sh).
