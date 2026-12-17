# Lesson: a changed constant gave the old test numbers: bytecode cache (#925)

I edited LIST_BODY with sed and re-ran a test that loads serve-comms-app.py with importlib. Two runs printed the same size. The .pyc cache is keyed on file mtime in whole seconds and file size; an edit of the same size inside one second kept the old bytecode. Also, dropping empty keys inside `issue_list` broke `r["q"]` in the queue-order route: shape changes belong in the reply function (`list_json`), not in the shared row builder.

Check: run `python3 -I -B` and `find modules/comms-app -name __pycache__ | xargs rm -rf` after editing a constant by sed; `python3 -I -B modules/comms-app/tests/test_list_size.py`.
