# Lesson: cut long evidence in the middle, not at the end; results sit at the end (#1661)
Topics: testing
<!-- Index: Lesson 1661: keep head and tail of long evidence || check-claims false "no" -->

A kept output ends with the result lines and "exit: N". Cutting it to the first 20 KB drops them, and the model rightly says "no". Keep both ends and mark the cut. Tell the judge what a saved-output file looks like ("$ COMMAND" first line is not a result). Test with a padded fixture where the claim line is only at the end, and a twin where the opposite line is only at the start.
