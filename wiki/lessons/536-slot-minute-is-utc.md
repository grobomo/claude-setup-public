# Lesson: a slot counted in epoch minutes is a UTC minute; shift it before showing local time (#536)

The health runner picks each check's minute as `crc32(NAME) mod period`, counted in minutes since the epoch. The epoch is UTC midnight, so slot 2 of a 3h check means 00:02, 03:02, ... UTC. Showing ":02" is right on this server (UTC-6, whole hours) but wrong in a zone like +05:30, where the check runs at :32 local. The first draft printed the raw slot and its test ran under TZ=UTC, so a mutant that dropped the shift survived until a test ran under TZ=Asia/Kolkata.

Rule: when a schedule is computed from epoch arithmetic, convert with the local UTC offset (`time.localtime().tm_gmtoff`) before showing a clock time, and test in a zone with a non-hour offset.

Check: run the view with `TZ=Asia/Kolkata`; a 1h check with slot 59 must show ":29".
