# Lesson: a reviewer can only clear a finding the evidence of which it is given (#5216)
Topics: testing workers

If a rule says "open unless the input shows it done", the input must carry every kind of evidence a finding can be about (here CI results), or the finding never clears. Use the shared newest_runs helper, not a raw loop.
