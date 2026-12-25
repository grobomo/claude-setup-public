# Lesson: a master-log line written at level 0 is dropped before its rule can raise it (#3008)
Topics: monitoring testing

A part's rule file can give a kind level 1, but tools/master-log drops level 0 at add(), before any rule is read. So write the real level in the caller, and test through the real tools/master-log in a temp MASTER_LOG_DIR (part of #1728).
