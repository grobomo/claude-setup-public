# Lesson: a sensor is one guarded call to pain-raise with a PAIN_CMD override (#1975)
Topics: testing

Add the raise only on the failing path, ignore its failure (`|| true`), and keep the exit code. Test with a fake PAIN_CMD that logs its arguments: assert one call on failure, none on pass, and the catalog kind/source. Mutate the kind to see the test go red.
