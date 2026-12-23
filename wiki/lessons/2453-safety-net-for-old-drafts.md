# Lesson: when a prompt is fixed, also normalise the old drafts it may still produce (#2453)
Topics: testing

A gate refused claims that cited an Evidence entry the post did not have. The prompt was fixed, but drafts written earlier still carried "(evidence 3)". The poster now rewrites any number above the entry count to 1 and logs the count. A second fix: a facts-only fallback in two parts posted the same facts twice; track "already posted" in the run state.

**Lesson:** fix the source, then add a cheap rewrite at the last step before the gate for artefacts made before the fix. Test it with a stub gate that refuses what the real one refuses.
