# Lesson: a gate refusal of part of a draft must not discard the clean part (#4250)
Topics: wiki-and-docs

**Lesson:** when a filter or gate refuses a whole batch, the fallback path needs its own no-model way to keep the clean part. A model step that can return "nothing" is a single point of failure: keep its raw output and test a reflowing one. A whole-batch limit (claim count) is solved by splitting the batch, not by asking a model to cut.
