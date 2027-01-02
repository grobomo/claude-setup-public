# Lesson: parse a title tag in one shared module, and test its open forms (#4962)
Topics: workers

Three files each held their own copy of `\(part of #(\d+)\)`; a title "(part of #N; text)" matched none, so cards sat held for a P0. Put a tag parser in one module and test every way a title can continue it (";", ",", ")"). Check: tests/test_part_of_parser_4962.sh.
