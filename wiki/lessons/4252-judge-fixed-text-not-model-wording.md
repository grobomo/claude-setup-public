# Lesson: feed a judge text the code fixes, not wording a model rewrites each run (#4252)
Topics: testing

A model-as-judge stage fed by a model-as-extractor stage varies in both. A stability measurement that freezes the first stage (decision 0285) cannot see the flip. Give the judge a text the code derives (the reply's own line), then vote across calls. Test with a fake extractor that rewords each run, and mutate the fix away to see the test fail.
