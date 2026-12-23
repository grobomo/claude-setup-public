<!-- Index: vps-builder files README || the shared files the playbooks copy (#2460) -->
# vps-builder files

- `fleet-log-ca.crt`: public certificate of the fleet log CA. `log-sender-local.yml` points `vps_log_ca_cert_src` at it, so senders trust the log host. Public data only: the CA key is never kept here.

Role-specific files live inside the role (for example `roles/vps_cis_baseline/files/`).
