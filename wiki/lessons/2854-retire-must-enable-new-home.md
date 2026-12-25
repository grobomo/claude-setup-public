# Lesson: retiring a timer into a shared one must also turn the job on there (#2854)
Topics: deploy-and-services shell-and-scripts

A hand retire disabled the old timer; nothing enabled the job in weekly-report, so the report was off for 21 h. Make the retire loop enable the new home, and add a check that compares the retire list with the enable files.
