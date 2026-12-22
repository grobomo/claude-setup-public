# Lesson: read the fence role inside the write's BEGIN IMMEDIATE, so a role change cannot slip in (#2069)
Topics: deploy-and-services security

A second connection's UPDATE of the role blocks (database is locked) while Store.write holds the write lock, so check and commit are one step. A new table also needs adding to the domain-table exclusion list in tests/hub/test_store.py.
