# Lesson: open every output fence with ```text, never bare (#629)

The #440 guard reads a bare ``` fence as a block of commands and
refuses lines starting with a command word. A table with the header
"type open new closed" tripped it, and the daily reflection stayed
unposted for a day. A guard added later can break an older script
that writes to the same channel.

Also: a script that posts must raise an alert when the post is
refused. A journal line is not a signal.

Check: run `ask_rules.bad_commands` on the text your script
generates, in a test. A refused post must queue an alert.
