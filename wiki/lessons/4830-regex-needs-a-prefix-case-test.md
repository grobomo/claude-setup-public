# Lesson: a route-scan regex needs a test for every route form (#4830)
Topics: testing

The map regex wanted "if p " plus a space, so `if p.startswith(` never matched and the map had no wiki area. A test that feeds each syntactic form (== and startswith) catches it; a freshness test alone cannot, since it compares the builder with itself.
