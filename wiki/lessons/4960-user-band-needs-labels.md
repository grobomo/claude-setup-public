# Lesson: a priority band in the filer must also set the labels the router gates on (#4960)
Topics: workers testing

#4945 ordered user keys first in the filer, but the router gates on labels, so the card still waited behind the P0. Check: tests/test_filer_route_label.sh asserts the user row's --label P1 and p0-of-N.
