# Lesson: an Ansible meta task ignores `when`, and a test can still reach its ssh branch (#4254)
Topics: testing shell-and-scripts

- `meta: reset_connection` warns "does not support when conditional" and always runs. Put it outside the `when` block, say so in a comment, and keep only the real ssh-only tasks (ping, confirm) in the block.
- To test the ssh branch without ssh, make "am I local" a role variable (`vps_key_only_local`, default from `ansible_connection`) and override it in the test while the play stays `connection: local`.
- A copy of our own helper script on every run would make "already off" report changed=1; set `changed_when: false` on that copy so a no-op run reports changed=0.
