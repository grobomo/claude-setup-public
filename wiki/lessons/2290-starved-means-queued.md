# Lesson: "starved" must mean no Queued card; Now cards are already being worked (#2290)
Topics: workers

A card in Now is taken, so counting it as startable kept the planner silent while workers idled. Pin the status set with a test that has only Now cards, and a mutation that adds Now back (#2290).
