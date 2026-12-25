# Lesson: when every item cannot be checked, pick a fixed sample by a hash of the id and give the rest no row at all (#3070)
Topics: workers testing

- A rate cap (one draft per 5-min tick, 288 a day) under the arrival rate (475 a day) makes a "0 missing" bar impossible; more throughput only moves the limit.
- A hash of the id (sha256 prefix mod 100 < percent) is stable across ticks and hosts and ignores content and time, so the sample has no bias like "newest first".
- Filter at both ends: the producer (tick) skips unsampled items, and the comparer gives them no row, else they count as `missing` or `extra`.
- Keep an escape hatch that restores the old result exactly (`PHASE5_SAMPLE_PCT=100`) and test it.
- Old tests that build items with arbitrary ids must pin the percent to 100, or they start failing by chance of the hash.
