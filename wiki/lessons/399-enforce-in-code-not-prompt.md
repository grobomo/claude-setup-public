# Lesson: if a step must happen every time, do it in the router, not in the prompt (#399)

#388 asked the worker, in its prompt, to post its last message on the PR so fix runs see it. A prompt is a request, not a guarantee. The router now posts it itself (`route-act prnote`) when a run ends with a PR. The worker's text is untrusted, so it goes through `clean()` (no links, no @, no hidden markers), is capped, has backticks swapped out (cannot close the quote) and is labelled as DATA.

Check: `bash tests/test_route_cards_to_workers.sh` (P1-P6); delete the `clean()` call and P2 fails.
