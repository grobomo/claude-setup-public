# Lesson: a new outbound call needs a fake in every suite that reaches it (#779)

#779 added a secretary alert to the router's stop path. tests/test_route_cards_to_workers.sh already faked the secretary (ROUTE_SECRETARY_CMD), but tests/test_route_remote.sh did not: before the fix it never reached a secretary call, so nobody noticed. With the new alert, the remote M tests would have run the real tools/secretary and queued alerts into live state. The fake also gave the tests something to count ("exactly one alert").

A related trap: `grep -c PATTERN FILE` prints nothing when FILE is missing, so `[ "$(grep -c ...)" = 0 ]` fails for "no alerts yet". Create the file in the test's reset step (`: >FILE`) so it always exists, then `grep -c PATTERN FILE` prints 0 on an empty file. Do not pipe through `cat`: shellcheck flags it as SC2002 (a style note, hidden by `-S warning` but failing CI, which runs plain `shellcheck`).

Check: when code under test gains a call to another tool, grep each suite that drives that code path for the tool's override variable (here ROUTE_SECRETARY_CMD); add the fake where it is missing.
