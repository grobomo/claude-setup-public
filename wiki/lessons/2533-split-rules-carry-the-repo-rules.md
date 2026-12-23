# Lesson: a prompt that writes cards must state the repo rules itself, or the cards copy wrong ones (#2533)
Topics: workers

Split cards told workers to wrap README prose at 38 columns and to "not edit" a README that tests/test_readmes_name_their_parts.sh checks. Both came from the splitter guessing. Fix: SPLIT_RULES in tools/route-start now states both rules, and tests/test_route_split_rules_text.sh greps for them (#2533, part of #1728).
