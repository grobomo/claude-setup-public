# Lesson: two tools that judge the same CI rollup must call one rule on the whole rollup, and "tried" marks only for refusals that cannot change (#2074)
Topics: merge ci

A per-row wrap hid the "newest run per name" rule, so an old failure read red in one tool and green in the other. A "tried this head" mark set before a call that can only wait stopped the retry for good, silently.
