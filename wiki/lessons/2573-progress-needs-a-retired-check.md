# Lesson: a progress report must check the end state, not a word hit (#2573)
Topics: monitoring

A grep -w hit in a runner counted as "done", but it matched comment lines and say texts. Done now means named on a live line AND the old unit is retired; named only is "half". Strip comment lines and quoted text before matching. **Lesson:** count evidence of the end state, not mentions of the name.
