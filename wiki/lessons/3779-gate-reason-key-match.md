# Lesson: a gate reason may name a card only by a key or #N, so match unique keys, and a second unmatched refusal should post the rest, not drop everything (#3779)
Topics: workers testing

Tick 03:02 lost every card: the refusal named only "dl-888eea36 ... part of #1728", no quoted line. Match a dl- key or #N that exactly one item holds (never the p0 number, never a shared key). When the second refusal still matches nothing, post the cards that remain instead of ending with "refused twice".
