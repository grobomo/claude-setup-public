# Lesson: check the tests before applying review advice to remove a line (#3045)
Topics: pain

The auto-review said to drop a catalog kind as out of scope. A test (#3025) fails on any raised kind missing from the catalog, so dropping it breaks main. Run the tests with the change applied before following advice; fix the text that was wrong instead.
