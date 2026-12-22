# Lesson: a test that undoes "the latest migration" by number breaks on the next one (#2124)
Topics: testing

<!-- Index: Lesson: undo the newest migration by count || restore-hub schema test -->

The restore-hub schema test undid migration 004 by hand. When 005 landed, the copy still showed schema 5 and the test failed on main. No local-tests.d conf ran it, so the pre-push hook said nothing.

**Lesson:** build the older copy from migrations 001 to N-1 (N = highest number found), never name a number. And map every test to the code it guards, including the data folder (modules/hub/migrations/), or a change there is never tested before push.
