# Lesson: mask the noise first, then compare bytes, so a real change is never hidden (#1806)
Topics: testing

Shadow-compare code-only reports by masking timestamps and then comparing exactly. Do not loosen the compare itself (no fuzzy match): the mask is the only allowed noise. Test both sides: equal after masking, and one changed byte gives `differs`.

Check: mutate the mask to a no-op; the equal-after-masking test fails.
