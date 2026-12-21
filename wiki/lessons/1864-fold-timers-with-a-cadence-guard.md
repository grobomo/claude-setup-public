# Lesson: to fold timers with different schedules, put every slot in one timer and let the runner skip jobs with no slot since their last run (#1864)
Topics: deploy-and-services

One timer with several `OnCalendar=` lines fires for every job, so the service must decide per job. A stamp file per job plus "newest slot <= now" gives each job its old times, and `Persistent=true` catch-up runs each overdue job once, not once per missed slot. Two gotchas: write the stamp before the job runs, or a failed job reruns at every other job's slot; and seed a missing stamp without running, or the first install posts every report at once. In a oneshot unit a failing `ExecStart=` stops the later ones, so run the jobs from one script that keeps going and exits 1 at the end; `OnFailure=` still fires.
