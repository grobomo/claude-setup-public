# Lesson: when a caller waits on a slow side effect, write the durable state and detach the sync (#1555)
Topics: workers board-and-github

route-act now ran board agent then board sync-now in series (about 64 s) inside the router tick. The task line already is Now's one way in (#219), so the sync is only a view update. Write the line, start sync-now detached (own session, output to a log), return. Its focus sets the Agent field; the tick's agent action repairs a miss (#357).

**Lesson:** detach only what is rebuilt from durable state. Test it with a stub that sleeps 5 s and assert return under 2 s, then wait and assert the stub still ran.
