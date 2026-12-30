# Lesson: a promise made in prose is lost unless code checks it (#4240)
Topics: comms-app testing

The receptionist promised "next reply" and never sent. Take the last-tag-only shortcut out of any parser that can see several, and add a check that compares promise words with the actions taken. Check: tests/test_comms_app_multi_route.py.
