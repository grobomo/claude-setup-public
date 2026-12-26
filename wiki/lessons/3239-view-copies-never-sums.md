# Lesson: a score screen copies the reader's values and filters banned keys again (#3239)
Topics: comms-app
The reader already drops total/sum keys, but the screen drops them too: two cheap filters mean a bug in one layer cannot show a total. **Lesson:** when a rule is a safety property (no total, no 0 for missing), enforce it at each layer and test the page text.
