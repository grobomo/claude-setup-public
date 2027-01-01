# Lesson: when a tool automates a chore, update every hint that still tells a human to do it (#4777)
Topics: workers shell-and-scripts

tools/write-qa-notes (#1076) posted QA notes hourly, but session facts kept saying "write a short status, then board qa-note", so the manager did 125 notes by hand. When building an automation, grep for the old hand instruction and replace it with "posts by itself at HH:MM" plus the exception the tool hands back (RCA 0192).
