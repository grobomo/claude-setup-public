# Lesson: an audit may call a change "planned" only with proof, not by name (#279)

The gsu audit alerted on a sudoers.d file that the plan had installed through a pinned `gsu-file` step. The fix explains it only when four things hold: the file's sha256 equals the hash on a plan line, gsu's root copy still has that hash, a step that actually ran used `$GSU_FILES/NAME`, and the plan line exists. Any mismatch still alerts. Same pass: `find -perm -2000` also matched directories (setgid journal dirs); add `-type f`.

Check: for each rule that silences an alert, write one test where the proof is missing (wrong hash, skipped step, other name) and watch it still alert. Mutation: delete the proof check and see that test fail.
