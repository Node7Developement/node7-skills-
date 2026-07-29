# NODE7 Recipe Installation

1. Place `node7-skills` in the server resources folder.
2. Keep `Config.Database.AutoCreateTable = true`, or import `recipe/node7-skills.sql`.
3. Add `exec @node7-skills/recipe/permissions.cfg` when ACE rules are not merged automatically.
4. Use this start order:

```cfg
ensure oxmysql
ensure node7-core
ensure node7-skills
```

5. Award XP from server-side job logic only:

```lua
exports['node7-skills']:AddJobXP(source, 5, 'completed_job_action')
```

Existing `node7_skills` XP rows are preserved. Version 2 automatically adds activity columns and creates `node7_skill_activity` when automatic database setup is enabled.

No changes to `node7-core` are required.
