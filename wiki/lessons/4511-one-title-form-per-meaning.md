# Lesson: when a parser accepts only fixed forms, the grader must refuse the near-miss forms before review, or the parser's default wins silently (#4511)
Topics: workers board-and-github

The sweep read "(part of #N)" and "(PR n of m)"; a worker wrote "part 1", and the default "lead #N = done" verified the whole card. Fix both ends: the parser learns the common near-miss, and the preflight grader refuses it with the accepted forms printed. Pair it with a heal step for misses that already landed. Source: wiki/rca/0115-part-1-pr-verified-whole-card.md.
