# Lesson: projects.md's table is repos only; a module there trips the leak scan (#1322)
Topics: leaks wiki-and-docs

The daily leak scan (#205) compares the first column of the table in wiki/inventory/projects.md with the repos that have the `claude-created` topic. A module inside an existing repo (role-agents) has no topic, so listing it as a row raised a P1 card. Describe modules in a note below the table instead.
