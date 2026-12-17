# Lesson: a measured text width from a log identifies the font without a browser: sum the glyph advances from candidate font files (#1033)

CI's comms-app log printed one number: a 17 px probe string ("The quick brown fox jumps over the lazy dog 0123456789") is 435.7 px wide in the app. No browser runs in this account (#694), and the CI runner was not reachable. A 40-line Python reader (cmap format 4 + hmtx tables, no library) summed the glyph advances of the same string in each candidate font file: Liberation Sans 435.7 (exact), Red Hat Text 438.0, Noto Sans 458.8 (the local image), DejaVu Sans 495.9 (what PR 787 had guessed). So CI's Chrome maps the app's sans-serif to Liberation Sans (Arial metrics), and the fix was to give the local check that font, not to force a new font on CI.

Two traps on the way (PR 787): a probe on a blank page gives another face than the app page (lang="en"), and a probe taken while a forced font is active measures the forced font, not the machine's. Measure in the same page and state as the checks.

Check: `python3 -I modules/comms-app/tests/test_local_ci_font.py` check 3a recomputes the width from the shipped file and compares it with CI_FONT_WIDTH.
