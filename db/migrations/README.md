# Migrations

Plain `.sql` files named `NNNN_description.sql` (e.g. `0002_add_achievements.sql`).
Apply order is numeric filename order; `SaveManager._migrate()` runs every file
whose number is greater than the current `meta.schema_version`, then bumps the
version. Never edit an applied migration — add a new one.

`db/schema.sql` is the baseline for fresh installs only (version 1). If you
change table shape, add a migration here *and* update schema.sql to match.

M1: no migrations yet (baseline schema v1).