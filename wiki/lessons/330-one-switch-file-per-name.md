# Lesson: stop one thing with one small file per name, and make every starter read it (#330)

"Stop all" was one file (STOP-ALL) that every starter checks. For "stop only claude3" the same pattern works: one file per name in STATE/STOP-ONE/NAME. The work is not the file, it is finding every place that STARTS that Claude: the router (new card, fix run), route-start (the choke point, so a stale router cannot start it), and start-claude-work (the manager). Miss one and the Claude comes back by itself.

Two traps found on the way:
- A stop that waits for a ship is only right for the manager session. A worker's run is not a ship, so waiting would only make the button slow.
- Sharing one status file between "all" and "one" made the app show the wrong state. Give each switch its own status file (NAME.status next to NAME).

Check: `grep -rn STOP-ALL tools modules` lists the starters; each one needs a matching STOP-ONE check, and the mutation "starter ignores the file" must fail a test.
