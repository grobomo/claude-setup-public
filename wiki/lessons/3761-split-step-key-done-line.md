# Lesson: a split run that finds its step key already on main must say so in a line the router can read (#3761)
Topics: workers testing
<!-- Index: Lesson 3761: split step key already on main closes the key || delegate --done from the router -->

An empty split result was stored as "found nothing" even when the run had a step key whose request main already had, so the key stayed open and was offered again. The prompt now asks for the line `Step key done: KEY (SHA or #N)`; the router closes the key with `delegate --done KEY` only when KEY is a claim of that worker made since the run started (the router keeps no key of its own, so the claims file is the proof). A key claimed by another worker, or unknown, is ignored.

Check: tests/test_route_split_step_key_done.sh (8 cases); run-mutation on the --done call and on the worker match both fail it.
