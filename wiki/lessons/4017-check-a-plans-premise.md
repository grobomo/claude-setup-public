# Lesson: check a plan's premises in the code before copying them (#4017)
Topics: workers testing

The plan for #4017 said to post "the same chat post path sticky-note-pain uses", but that job only calls tools/pain-raise; it posts nothing in the chat. A quick read of the sibling showed it. The README also names job tests with underscores (`test_clock_job_NAME.sh`, dashes as underscores) and says jobs need no README bullet (line 2 header), while the plan said dashes and a bullet.

Rule: read each file a plan names before following it. When a premise is wrong, pick the simplest honest design, make the missing part an injected command (here `NOTE_POST_CMD`) and say so in the PR.
