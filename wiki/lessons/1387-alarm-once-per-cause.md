# Lesson: a daily alarm needs a stamp, or it files a card every day (#1387)
Topics: testing

A daily timer that adds a board card whenever a condition holds would add a card each day until the fix. The cert check stamps the expiry date it alarmed for and stays quiet on repeats. Test the repeat run, not only the first.

Check: run the check twice on a 5-day cert; the fake board must see one call (tests/test_check_cloud_cert_expiry.sh).
