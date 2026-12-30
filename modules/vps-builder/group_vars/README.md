<!-- Index: vps-builder group_vars README || defaults for every server (#2460) -->
# vps-builder group_vars

- `all.yml`: defaults for every server: `vps_timezone` (time zone) and `vps_admin_group` (admin group, `wheel`). Override per host in your inventory (see `inventory.example.yml`).

- An empty `vps_timezone` (`""`) keeps the server's own time zone. `inventory.local.example.yml` sets it that way as a host var of localhost (a host var beats `all.yml`; a line under `all: vars:` would lose). Set values in the inventory copy, never with `-e` (lesson 1112).

Role settings with more detail are in each role's `defaults/main.yml`.
