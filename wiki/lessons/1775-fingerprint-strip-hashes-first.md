# Lesson: strip hashes before digits, or each hash leaves different letter stubs (#1775)
Topics: pain

Stripping digits first turns "a1b2c3d" into "abcd" and "9f8e7d6" into "fed": two hashes of one PR no longer merge. Remove whole hash tokens first, then digits. Test with two different real-looking hashes, not one. A short hash ("head abc") needs a keyword rule; a bare 3-letter hex word cannot be told from English.
