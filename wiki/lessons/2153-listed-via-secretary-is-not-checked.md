# Lesson: a poster listed "via-secretary" was never checked for its voice, so a gated voice went unseen for weeks (#2153)
Topics: general
<!-- Index: Lesson: via-secretary posters are now checked for an exempt voice (#2153) -->

The health runner said its "failed again" alert with the voice "L4 health-checks". The claim gate (#1607) exempts only a last word of router or service, so about 659 alerts a day were refused and the runner retried the same text forever (same class as #1823, #2010). The posters list only checked that the file mentions secretary.

Check: tests/test_posters_exempt_voice.py reads each `--as X` of every via-secretary poster and fails on a gated voice. Three older posters (alarm agent, L2 triage, vpn login alert) are marked `gated-voice-todo` in the list: each needs its own card (service voice or a refusal check).
