# Lesson: the voice test reads `--as X` literally, so a voice passed through a parameter escapes it (#2165)
Topics: general
<!-- Index: Lesson: gated posters need gated-voice-ok with a real Evidence test (#2165) -->

Fixed text posts with "L4 service" (vpn logins, "alarm is back"). Model prose (alarm brief, L2 triage) keeps a gated voice and adds its own `Evidence:` part, and a refusal is logged with the text (alarm agent log, l1-unsent.jsonl). Those two are marked `gated-voice-ok` in tests/claim-gate-posters.txt, so tests/test_posters_exempt_voice.py skips them: their own tests check the Evidence part in argv instead.

Rule: do not rename a voice variable to hide it from the static check; the note word is the honest way, and the poster's test must prove the Evidence part.
