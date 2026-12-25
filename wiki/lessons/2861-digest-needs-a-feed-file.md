# Lesson: a summary question needs the data in the file the bot reads (#2861)
Topics: comms-app

The receptionist reads only its own folder, so "summarize the digest" failed because recent.md never held it. When a user asks the bot about X, first check that X is copied into its folder.
