<!-- Index: vps-builder group_vars README || defaults for every server (#2460) -->
# vps-builder group_vars

- `all.yml`: defaults for every server: `vps_timezone` (time zone) and `vps_admin_group` (admin group, `wheel`). Override per host in your inventory (see `inventory.example.yml`).

Role settings with more detail are in each role's `defaults/main.yml`.
