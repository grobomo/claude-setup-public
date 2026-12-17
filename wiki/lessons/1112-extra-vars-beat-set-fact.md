# Lesson: in Ansible, -e extra vars beat set_fact, so a test that sets the same variable with -e cannot see the role change it (#1112)

The pre-signed path ends with set_fact vps_log_cert. My first test passed vps_log_cert with -e and still saw the old value. Put test values in play `vars:` instead; real runs use inventory, which set_fact beats. Source: Ansible variable precedence docs (docs.ansible.com, "Using variables").
