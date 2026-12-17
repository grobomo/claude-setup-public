# Lesson: a module tested only through its callers needs its own unit test (#1032)

tests/test_card_images.sh drove card_images.py through secretary and route-start, so no test named find() or fetch() directly. A fake gh passed as the `gh=` argument lets a stdlib unittest cover them with no network. **Lesson:** inject the external command as an argument; the test then needs no PATH tricks.
