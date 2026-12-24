# Lesson: the clock manifest has no weekday, so a weekly job runs daily and exits early (#2591)
Topics: deploy-and-services
Folding a weekly timer into the clock: `at` fires once a day, so the job script checks `TZ=America/Chicago date +%u` and exits 0 unless Monday. Also grep the installer for the unit name: its enable loop lists units by name and fails once the files are gone.
