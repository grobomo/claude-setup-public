# Lesson: a module-level ZoneInfo breaks import where tzdata is missing (#4672)
Topics: testing

Wrap ZoneInfo("America/Chicago") in try/except ZoneInfoNotFoundError and fall back to a fixed offset, so one missing system file cannot fail every import. Test it by making ZoneInfo raise.
