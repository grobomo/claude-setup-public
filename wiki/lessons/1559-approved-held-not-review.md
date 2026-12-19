# Lesson: a wake list must count only work that needs the waker (#1559)
Topics: router

The router "review" list woke the manager for PRs that already had a manager OK and were only held by P0 (#555). A list that triggers a wake must hold only items where the waker can act. Move the rest to a separate key (approved_held) so they stay visible but silent. Test with one waiting plus approved PRs and count each list.
