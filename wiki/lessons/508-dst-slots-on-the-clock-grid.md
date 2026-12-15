# Lesson: make calendar slots land on the local clock grid, or "next" and "previous" drift across DST (#508)

The first design cut 3-hour rows by adding 3 real hours to the start. Fine in a test with TZ=UTC. In America/Chicago on 2027-03-14 the window after 22:00 started on a 3-hour grid shifted by one hour, so "later" then "earlier" did not return to where you began. The fix: slot edges are the next local hour that is a multiple of the step, found by walking real hours (not mktime, which is ambiguous when a local hour repeats). Then rounding down an edge gives the edge itself.

Rule: a window start must survive being rounded down again (floor(floor(x)) == floor(x)), because the page rounds every `from=` it receives. Test it per view, in a DST zone, on the DST dates, and also assert the edges are on the grid; a test that only checks "windows tile" passes for a wrong grid (the mutation check showed that).

Check:

```
T=modules/comms-app/tests
bash $T/test_serve_comms_app.sh >o
grep 'CA1[2-4]' o
```
