# Lesson: tools/master-log drops level 0, so test the writer call with a fake command (#2977)
Topics: testing

A level 0 add returns "written: False", so master.jsonl never shows it. Test it by pointing MASTER_LOG_CMD at a fake that records its arguments.
