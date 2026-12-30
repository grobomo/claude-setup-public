# Lesson: scope a gate to the speaker it was written for (#4298)
Topics: board-and-github

A check meant for manager replies (#4148) caught tool posts too, because both used the default speaker. When adding a gate, test one post from every caller, not only the one you had in mind. Name the exempt caller explicitly (env var), never "everything that is not X".
