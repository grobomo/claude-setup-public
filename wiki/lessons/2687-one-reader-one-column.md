# Lesson: one shared reader for a field, or the other caller silently writes None (#2687)
Topics: testing

The day-1 import added the column in its own reader, so the follower (plain read_board) would have overwritten imported columns with None on the first changed card. Put the field in the one shared reader and have every caller use it; test with a card that changed after T0.
