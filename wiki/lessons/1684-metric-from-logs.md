# Lesson: derive a flow metric from the log lines the train already writes (#1684)
Topics: shell-and-scripts testing

Batch tokens are pruned after 24 h, so they cannot give "landed". The sweep's log lines (built [..] / merged in train order) are the durable record. Parse them with a strict regex and skip anything else, so one bad row never breaks the metric. Return null, not 0, when there is nothing to divide by.
