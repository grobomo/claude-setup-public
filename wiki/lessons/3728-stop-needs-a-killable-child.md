# Lesson: a Stop button needs the child process in a registry and its own process group (#3728)
Topics: testing
<!-- Index: Lesson: a Stop button needs a killable child (#3728) -->

`subprocess.run` hides the child, so no other request can stop it. Use `Popen(start_new_session=True)`, keep it in a lock-guarded global, and kill the whole group (`os.killpg`) so a wrapper cannot leave the real turn running. Mark the turn "cancelled" so its handler returns the question back instead of an error, and never logs or routes it.

Test it with a fake child that sleeps 60 s and writes its pid: assert the pid is dead within 5 s, and that a cancel without the token is refused and the pid stays alive.
