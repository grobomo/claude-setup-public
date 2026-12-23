# Lesson: a split run must file the Plan's own "Card N:" items before its own ideas (#2522)
Topics: workers testing

A P0 Plan that lists "Card N:" items already says what to build. The split prompt let the worker pick freely, so planned cards were dropped and idle workers got new ideas instead. SPLIT_RULES in tools/route-start now says: propose each "Card N:" item first, title as written, unless main has it or an open PR touches its files; own ideas fill only the slots left.

Check: bash tests/test_route_split_plan_cards_first.sh renders the prompt and looks for the rule.
