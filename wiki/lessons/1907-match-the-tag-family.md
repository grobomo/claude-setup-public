# Lesson: match a tag family, not one literal tag, and never store a "no value" marker as a real key (#1907)
Topics: workers testing

plan_hash only matched "[L4] Plan:", but the secretary posts "[L4 claude] Plan:", so the hash was "none" for every secretary Plan. split_nothing then stored "none" as the already-asked item and silenced all later p0 items. Two fixes: the regex takes any "[L4 ...]" tag, and "none" (no Plan comment) is never remembered as asked.

Check: tests/test_route_split_backoff.sh C1-C4; a mutation of either fix fails one of them.
