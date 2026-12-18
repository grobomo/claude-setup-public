# Lesson: a guard that takes a list must refuse input that is not a list of paths (#1250)

check-protected-paths given a bare PR number treated it as a path that matches nothing and exited 0 ("not protected") for a protected PR. A guard must fail closed on input of the wrong kind (exit 2), not read it as "nothing matched". Test the wrong-form input, for both arguments and stdin.
