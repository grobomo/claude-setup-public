# Lesson: a sensor that only prints its pain raises nothing (#2324)
Topics: pain

Each sensor needs a guarded raise (PAIN_RAISE=1 only, through PAIN_CMD) or the detector never sees its kind. The emits-catalog-kind test needs a failing fixture per sensor. **Lesson:** past-due serves two RCAs, so it raises both sources.
