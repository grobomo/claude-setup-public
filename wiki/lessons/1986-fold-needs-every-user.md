# Lesson: before folding a timer, check who runs it (#1986)
Topics: deploy-and-services

A per-user timer cannot move into one user's shared timer: the other users lose the job. Here each worker had its own clean-own-tmp timer, and the claude user's cleanups timer cannot delete files owned by workers. Fix: the shared timer covers its own user, and the others run the script at run start. Also remove the old unit from every installer list, or it is switched on again.
