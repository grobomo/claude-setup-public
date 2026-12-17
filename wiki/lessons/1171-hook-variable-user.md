# Lesson: a hook that matches literal names misses the same name in a shell variable (#1171)

block-sudo-probes matched `sudo -u claude[2-9]` literally, so `sudo -u $w` in a loop ran unlogged (#1142). Double-quoted text is blanked before matching, so `-u "$w"` shows as `-u "`: match that shape too. When a guard names values, also ask how the value can be spelled indirectly (variable, quotes, braces).
