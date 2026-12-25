# Lesson: a test that runs only when its own folder changes needs a daily run on main as backstop (#3038)
Topics: testing deploy-and-services

Three of 83 harness scenarios were red on main for days: CI ran each only when its folder changed, and the tools they run changed elsewhere. A daily clock job over the whole set (`red-scenario-check`) closes the gap without a path map to maintain. Test such a job with a fake runner (one red, all green, runner dead) and mutate it by skipping the run.

Check: `bash tests/test_clock_job_red_scenario_check.sh`.
