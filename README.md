<img width="1356" height="876" alt="skillsui" src="https://github.com/user-attachments/assets/ea01b330-ee2f-4d64-b204-958e63e24b26" />
[README.md](https://github.com/user-attachments/files/30516864/README.md)

# node7-skills









![Uploading skillsui.PNG…]()




<img width="454" height="341" alt="skills" src="https://github.com/user-attachments/assets/10a36ddd-d8fb-4707-a161-62b64c514624" />
















![Uploading skillsui.PNG…]()

Standalone profession progression for `node7-core`. This resource does not modify the core.

## Main features

- Full interactive black-and-gold skills menu opened with `K` or `/skills`.
- Proper NUI cursor focus while the menu is open and automatic focus release on close, pause, unload, or resource stop.
- Mouse, keyboard, ESC, and controller navigation.
- Passive middle-right HUD with current job skill, level, XP, recent gain, and next unlock.
- `/skillhud` toggles only the passive HUD.
- Player display preferences are saved with client KVP storage.
- Profession categories, detailed skill pages, overview statistics, perk milestones, certifications, and recent XP activity.
- Persistent XP, action counts, last activity information, and activity history by character `citizenid`.
- Automatic future-job skill registration.
- Server-authoritative XP with no client XP-award event.
- Existing v1 XP data is preserved. Automatic database migration adds the new columns and activity table.

## Start order

```cfg
ensure oxmysql
ensure node7-core
ensure node7-skills
```

Leave `Config.Database.AutoCreateTable = true` for automatic creation and migration, or import `recipe/node7-skills.sql`.

## Player controls

```text
K             Open or close the full skills menu
/skills       Open or close the full skills menu
/skillhud     Toggle the passive right-side HUD
ESC / B       Close the full menu
```

`RegisterKeyMapping` is guarded. On an older RedM artifact where it is unavailable, `/skills` still works and the resource continues starting normally.

## Award current-job XP

Call this only from a job resource's server-side code after successful work:

```lua
local success, result = exports['node7-skills']:AddJobXP(
    source,
    8,
    'mined_ore'
)

if not success then
    print(('[my-job] XP failed: %s'):format(tostring(result)))
end
```

For a job assigned several skills:

```lua
exports['node7-skills']:AddJobXP(source, 5, 'treated_patient', 'medicine')
```

## Explicit XP exports

```lua
exports['node7-skills']:AddXP(source, 'mining', 10, 'rare_ore')
exports['node7-skills']:RemoveXP(source, 'mining', 5, 'correction')
exports['node7-skills']:SetXP(source, 'mining', 2500, 'migration')
exports['node7-skills']:ResetSkill(source, 'mining', 'character_reset')
```

These accept an online server ID or a `citizenid`. `AddJobXP` requires an online player because it checks the current NODE7 job.

## Read progression

```lua
local skill, errorCode = exports['node7-skills']:GetSkill(source, 'mining')
local snapshot = exports['node7-skills']:GetSkills(source)

local allowed, current = exports['node7-skills']:HasLevel(source, 'mining', 15)
local modifier, currentSkill = exports['node7-skills']:GetModifier(source, 'mining')
```

## Perks and certifications

Perks and certifications are level milestones configured inside each skill definition. They do not directly alter another resource. Job scripts decide what each unlock permits.

```lua
local unlocked, perk, skill = exports['node7-skills']:HasPerk(
    source,
    'mining',
    'advanced_practice'
)

if unlocked then
    -- Permit the advanced mining action.
end

local certified = exports['node7-skills']:HasCertification(
    source,
    'medicine',
    'medical_license'
)

local perks = exports['node7-skills']:GetUnlockedPerks(source, 'mining')
local certifications = exports['node7-skills']:GetUnlockedCertifications(source, 'mining')
```

Skills without custom unlocks receive fallback milestones:

- Perks at levels 5, 25, and 50.
- Certifications at levels 10 and 50.

## Register future jobs and skills

```lua
CreateThread(function()
    while GetResourceState('node7-skills') ~= 'started' do Wait(250) end

    exports['node7-skills']:RegisterSkill('blacksmithing', {
        label = 'Blacksmithing',
        short = 'BSM',
        category = 'resources',
        description = 'Forging, repairs, and metalwork.',
        order = 140,
        perks = {
            {
                id = 'tempered_work',
                level = 20,
                label = 'Tempered Work',
                description = 'Allows advanced durability logic.'
            }
        },
        certifications = {
            {
                id = 'master_smith',
                level = 50,
                label = 'Master Smith',
                description = 'Allows master-grade recipes.'
            }
        }
    })

    exports['node7-skills']:RegisterJobSkill('blacksmith', 'blacksmithing')
end)
```

Several skills can be assigned to one job:

```lua
exports['node7-skills']:RegisterJobSkills('gunsmith', {
    'blacksmithing',
    {
        name = 'gunsmithing',
        label = 'Gunsmithing',
        short = 'GSM',
        category = 'resources',
        description = 'Weapon assembly, tuning, and repair.'
    }
})
```

## Server exports

| Export | Purpose |
|---|---|
| `RegisterSkill(name, data)` | Register or replace a skill definition. |
| `RegisterJobSkill(job, skill, data?)` | Assign one skill to a job. |
| `RegisterJobSkills(job, skills)` | Assign several skills to a job. |
| `RefreshJobs()` | Re-read jobs from `node7-core`. |
| `GetJobSkills(job)` | Get skills assigned to a job. |
| `GetPrimaryJobSkill(source)` | Get the current job's primary skill. |
| `AddJobXP(source, amount, reason, skill?)` | Award an assigned current-job skill. |
| `AddXP(subject, skill, amount, reason)` | Add explicit XP. |
| `RemoveXP(subject, skill, amount, reason)` | Remove XP without going below zero. |
| `SetXP(subject, skill, xp, reason)` | Set exact XP. |
| `ResetSkill(subject, skill, reason)` | Reset one skill. |
| `GetSkill(subject, skill)` | Get calculated skill data. |
| `GetSkills(subject)` | Get the full progression snapshot. |
| `HasLevel(subject, skill, level)` | Check a level requirement. |
| `GetModifier(subject, skill)` | Get the configured level modifier. |
| `HasPerk(subject, skill, perk)` | Check an automatic perk milestone. |
| `HasCertification(subject, skill, certification)` | Check a certification milestone. |
| `GetUnlockedPerks(subject, skill)` | Get unlocked perks. |
| `GetUnlockedCertifications(subject, skill)` | Get unlocked certifications. |
| `SyncPlayer(source)` | Force one player's UI/cache sync. |

## Client exports

```lua
exports['node7-skills']:OpenSkills()
exports['node7-skills']:CloseSkills()
exports['node7-skills']:ToggleSkills()
exports['node7-skills']:IsSkillsOpen()
exports['node7-skills']:IsSkillsHudEnabled()
exports['node7-skills']:SetSkillsHudEnabled(true)
exports['node7-skills']:GetCachedSkills()
exports['node7-skills']:GetCachedSkill('mining')
```

## Extension events

```lua
AddEventHandler('node7-skills:server:xpChanged', function(source, citizenid, skill, delta, newXP, level, reason)
end)

AddEventHandler('node7-skills:server:levelUp', function(source, citizenid, skill, newLevel, oldLevel)
end)
```

## Administration

```text
/skilladdxp [server id] [skill] [amount]
/skillsetxp [server id] [skill] [xp]
/skillreset [server id] [skill]
```

The commands accept NODE7 admin permission or the ACE rules in `recipe/permissions.cfg`.
