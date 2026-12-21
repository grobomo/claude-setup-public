# Lesson: a card can name the wrong hook file; grep for the real one first (#1712)
Topics: security shell-and-scripts

The card named deny-pipeline-actions.py (merge/approve rules) for raw gh posts. The real hook is deny-raw-gh-comment.py. Grep for the deny pattern before writing a test. Fixture-testing it found a gap: `gh pr review` was not denied. Added.
