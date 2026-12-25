# Lesson: tools/master-log drops level 0 lines, so a level 0 writer needs a stub in tests (#3102)
Topics: pain testing
<!-- Index: Lesson 3102: master-log drops level 0 || predict.py writes level 0 as the card says -->

`tools/master-log add` returns written=False for level 0 (see `add()`). predict.py follows the card (level 0) and its test uses a stub `MASTER_LOG_CMD` to see the call. Gotcha: the real log gets no line until the level is raised or the tool is changed. Check the callee's rules before choosing a level.

Also: replay "strictly before the day" with `k < day`; the mutation `<=` fails the same-output test.
