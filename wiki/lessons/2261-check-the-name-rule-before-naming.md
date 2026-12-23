# Lesson: before naming a file a caller runs, read the caller's name check; the card said past_due, but verify.py only runs ^[a-z0-9-]+$ (#2261)
Topics: testing

The card named the sensor files `past_due` etc. `verify.cleared()` refuses any name with an underscore, so those sensors would never run and every case would go to diagnosing. The files are `past-due`, `unsaved-work`, `session-overrun`; a test calls `verify.cleared()` by the catalog name, so a name the caller refuses turns it red.
