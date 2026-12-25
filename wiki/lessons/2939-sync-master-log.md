# Lesson: master-log drops level 0, so a level-0 rule kind must still be written at level 1 (#2939)
Topics: board-and-github testing
<!-- Index: Lesson 2939 || sync writes card lines at level 1 -->

The writer drops level 0 lines, but cards.json maps card.moved to level 0. The rules runner decides the real level, so a producer writes level 1 and the rule drops it later. Check the writer's own rules before copying a rule's level.
