# Lesson: build the browser driver in one helper, or a new driver option reaches only one runner (#3983)
Topics: testing shell-and-scripts

The survey and change runners each built PlaywrightDriver by hand. Neither passed the profile's logout_url (#3712), so a real run never logged out and its log lacked "session closed", while the fake driver (always has end_session) hid the gap in tests. Now run_survey.make_driver is the one builder, and tests/test_console_driver_logout.sh runs both runners with a stub pw_driver that records kwargs. Rule: test a real-driver option through the runner entry point with a recording stub, not only through the driver class.
