# Lesson: extra rsyslog text for the logging role goes in logging_custom_templates, not logging_custom_config_files (#5427)
Topics: deploy-and-services testing

The rhel-system-roles logging role with `logging_purge_confs: true` deletes every file in /etc/rsyslog.d that is not one it generated in this run, and only then copies `logging_custom_config_files`. So a custom file is removed and copied again on every run: the rerun reports changed and restarts rsyslog. `logging_custom_templates` takes raw rsyslog text (a ruleset and an input work as well as a template) and the role writes it into its own tracked 20-templates file, so the purge keeps it and the rerun is changed=0. Our box-only log socket (ruleset console_box, `call to_log_host`) uses that route. `call` may name a ruleset defined later in the file order; checked with `rsyslogd -N1` and a live `logger -u` on a throwaway socket.

Check: the sender rerun in modules/vps-builder/tests/test_log_forwarding_e2e.sh must say changed=0 with the box socket present (CI only).
