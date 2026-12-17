# Lesson: rolling a clock time forward a day needs a ceiling for short windows (#1168)

"Next 12pm" is right for a weekly limit. A 5-hour limit ends within 5 h, so a 12pm read at 12:02 means it already passed. Add a ceiling (reset <= now + window) and use the time the event happened (file mtime), not the read time. **Lesson:** when parsing "resets at HH", ask how far away it can be.
