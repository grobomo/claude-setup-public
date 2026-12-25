# Lesson: a "who went silent" check is only useful with a list of parts that are quiet on purpose (#2967)
Topics: testing general

A dry run of check-silent-parts on a copy of the live log flagged 4 of 7 parts (cards, hub, leak, resources). None is broken: they log only on a failure, so a healthy week is silent. Run such a check against real data before it goes live, and expect to fill the quiet-on-purpose list (here the rules entry `"expected": true`) in the same breath, or the daily lines become noise people learn to ignore.
