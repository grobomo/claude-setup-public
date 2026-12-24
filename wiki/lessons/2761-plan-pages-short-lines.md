# Lesson: in a plan page, put long command parts in variables so each line stays 38 columns (#2761)
Topics: wiki-and-docs
A plan page lists commands the user copies on a phone. Put long option groups in variables (P=..., then $P) so no code line passes 38 columns. Check with awk 'length>38'.
