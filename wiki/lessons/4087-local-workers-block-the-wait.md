# Lesson: a "wait until no claude runs" gate never opens on a host whose workers always run (#4087)
Topics: workers deploy-and-services

A runner that waits for every process named claude to exit was written for one manager session. Once local workers claude2-4 were added they always run, so the gate aborted after its timeout and 21 security notices sat for 3 weeks (RCA 0048). When a new always-on actor is added, grep for gates that wait on "none of this kind running" and pause the actor first. Test the root-only script as a normal user with fake id/runuser/getent on PATH; mutate the pause call to prove the test sees it.
