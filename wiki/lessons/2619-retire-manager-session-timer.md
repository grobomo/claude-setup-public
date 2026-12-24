# Lesson: retire a timer by removing its files and listing it in retired-units.d (#2619)
Topics: deploy-and-services shell-and-scripts

Removing a timer from the repo does not stop it on the server. Three parts: delete the unit files, make the installer disable and rm the old unit (so a re-run cleans up), and add a `retired-units.d/NAME` line so the user switch disables it. Keep the script if tests or other code still call it (grep first). A test must pin the installer so the enable line cannot return.
