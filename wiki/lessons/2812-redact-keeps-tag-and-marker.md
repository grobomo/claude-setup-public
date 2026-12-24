# Lesson: a redact must protect the tag and marker, and a mutation of the tag guard needs a test that matches the tag text (#2812)
Topics: secretary

`secretary redact` replaces a word only below the `[L4 ...]` tag and above a last marker line. My first mutation (drop the tag guard) survived because every test word was absent from the tag; a test whose OLD is "claude" (also in the tag) caught it. When a guard protects a region, pick a test word that occurs inside that region.
