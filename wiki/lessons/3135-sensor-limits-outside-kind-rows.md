# Lesson: a sensor's own limits go in a top-level catalog key, not in its kind row (#3135)
Topics: pain testing

`tests/pain/test_catalog.py` pins the exact field list of every kind row, so extra fields there turn it red. Put sensor limits under a top-level key named after the kind (like `predict`), and have the sensor read them at run time. A test that reads the same key keeps the fixtures in step when the limits change.
