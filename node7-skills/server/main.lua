local Node7Core = exports['node7-core']:GetCoreObject()

local Registry = {}
local JobSkills = {}
local RuntimeJobSkills = {}
local RuntimeDefinitions = {}
local Cache = {}
local SkillStats = {}
local ActivityCache = {}
local Loaded = {}
local SourceCitizen = {}
local RequestCooldowns = {}
local DatabaseReady = false
local RegistryVersion = 0

local tableName = tostring((Config.Database and Config.Database.Table) or 'node7_skills')
local activityTableName = tostring((Config.Database and Config.Database.ActivityTable) or 'node7_skill_activity')
if not tableName:match('^[%w_]+$') or not activityTableName:match('^[%w_]+$') then
    error('[node7-skills] Database table names may only contain letters, numbers, and underscores.')
end

local function copy(value)
    return Node7Skills.DeepCopy(value)
end

local function debugPrint(message, ...)
    if not Config.Debug then return end
    print(('[node7-skills] ' .. message):format(...))
end

local function waitForDatabase()
    while not DatabaseReady do Wait(50) end
end

local function uniqueList(values)
    local result, seen = {}, {}
    for _, value in ipairs(values or {}) do
        local key = Node7Skills.NormalizeKey(value)
        if key and not seen[key] then
            seen[key] = true
            result[#result + 1] = key
        end
    end
    return result
end

local function ensureColumn(columnName, definition)
    local rows = MySQL.query.await(("SHOW COLUMNS FROM `%s` LIKE '%s'"):format(tableName, columnName)) or {}
    if #rows == 0 then
        MySQL.query.await(('ALTER TABLE `%s` ADD COLUMN `%s` %s'):format(tableName, columnName, definition))
    end
end

local function ensureDatabase()
    if Config.Database.AutoCreateTable == false then return end

    MySQL.query.await(([=[
        CREATE TABLE IF NOT EXISTS `%s` (
            `citizenid` VARCHAR(64) NOT NULL,
            `skill_name` VARCHAR(64) NOT NULL,
            `xp` INT UNSIGNED NOT NULL DEFAULT 0,
            `action_count` INT UNSIGNED NOT NULL DEFAULT 0,
            `last_reason` VARCHAR(96) NULL,
            `last_gain` INT NOT NULL DEFAULT 0,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`citizenid`, `skill_name`),
            INDEX `idx_node7_skills_skill` (`skill_name`),
            INDEX `idx_node7_skills_updated` (`updated_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    ]=]):format(tableName))

    -- Safe migration for installations created by node7-skills v1.0.0.
    ensureColumn('action_count', 'INT UNSIGNED NOT NULL DEFAULT 0 AFTER `xp`')
    ensureColumn('last_reason', 'VARCHAR(96) NULL AFTER `action_count`')
    ensureColumn('last_gain', 'INT NOT NULL DEFAULT 0 AFTER `last_reason`')

    MySQL.query.await(([=[
        CREATE TABLE IF NOT EXISTS `%s` (
            `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            `citizenid` VARCHAR(64) NOT NULL,
            `skill_name` VARCHAR(64) NOT NULL,
            `delta` INT NOT NULL,
            `new_xp` INT UNSIGNED NOT NULL DEFAULT 0,
            `reason` VARCHAR(96) NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            INDEX `idx_node7_skill_activity_citizen` (`citizenid`, `id`),
            INDEX `idx_node7_skill_activity_skill` (`skill_name`, `id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    ]=]):format(activityTableName))
end

local function registerSkillInternal(name, data, suppressSync)
    local definition = Node7Skills.NormalizeDefinition(name, data)
    if not definition then return false, 'invalid_skill' end

    Registry[definition.name] = definition
    RegistryVersion = RegistryVersion + 1

    if not suppressSync then
        TriggerClientEvent('node7-skills:client:registryChanged', -1, RegistryVersion)
    end
    return true, copy(definition)
end

local function assignJobSkillInternal(jobName, skillName, skillData, suppressSync)
    local job = Node7Skills.NormalizeKey(jobName)
    local skill = Node7Skills.NormalizeKey(skillName)
    if not job or not skill then return false, 'invalid_job_or_skill' end

    if type(skillData) == 'table' then
        RuntimeDefinitions[skill] = copy(skillData)
        registerSkillInternal(skill, RuntimeDefinitions[skill], true)
    elseif not Registry[skill] then
        local supplied = {
            label = skill:gsub('_', ' '),
            short = Node7Skills.ShortCode(skill),
            description = ('Experience earned while working as %s.'):format(job),
            category = 'general'
        }
        RuntimeDefinitions[skill] = supplied
        local ok, err = registerSkillInternal(skill, supplied, true)
        if not ok then return false, err end
    end

    RuntimeJobSkills[job] = RuntimeJobSkills[job] or {}
    for _, existing in ipairs(RuntimeJobSkills[job]) do
        if existing == skill then return true, copy(RuntimeJobSkills[job]) end
    end
    RuntimeJobSkills[job][#RuntimeJobSkills[job] + 1] = skill

    if not suppressSync then
        RegistryVersion = RegistryVersion + 1
        TriggerClientEvent('node7-skills:client:registryChanged', -1, RegistryVersion)
    end
    return true, copy(RuntimeJobSkills[job])
end

local function buildRegistry()
    Registry = {}

    for name, definition in pairs(Config.SkillDefinitions or {}) do
        registerSkillInternal(name, definition, true)
    end
    for name, definition in pairs(RuntimeDefinitions) do
        registerSkillInternal(name, definition, true)
    end

    local jobs = (Node7Core.Shared and Node7Core.Shared.Jobs) or {}
    local rebuilt = {}

    for jobName, mappedSkills in pairs(Config.JobSkillMap or {}) do
        local job = Node7Skills.NormalizeKey(jobName)
        if job then
            rebuilt[job] = uniqueList(mappedSkills)
            for _, skill in ipairs(rebuilt[job]) do
                if not Registry[skill] then
                    registerSkillInternal(skill, { label = skill:gsub('_', ' ') }, true)
                end
            end
        end
    end

    for jobName, runtimeSkills in pairs(RuntimeJobSkills) do
        local job = Node7Skills.NormalizeKey(jobName)
        if job then
            rebuilt[job] = rebuilt[job] or {}
            local seen = {}
            for _, skill in ipairs(rebuilt[job]) do seen[skill] = true end
            for _, skill in ipairs(runtimeSkills) do
                if not seen[skill] then
                    rebuilt[job][#rebuilt[job] + 1] = skill
                    seen[skill] = true
                end
            end
        end
    end

    if Config.AutoRegisterJobs ~= false then
        for jobName, jobData in pairs(jobs) do
            local job = Node7Skills.NormalizeKey(jobName)
            if job and not (Config.ExcludedJobs and Config.ExcludedJobs[job]) then
                if not rebuilt[job] or #rebuilt[job] == 0 then
                    local skill = job
                    local label = tostring((type(jobData) == 'table' and jobData.label) or job:gsub('_', ' '))
                    if not Registry[skill] then
                        registerSkillInternal(skill, {
                            label = label,
                            short = Node7Skills.ShortCode(label),
                            description = ('Experience earned while working as %s.'):format(label),
                            category = 'general',
                            order = 1000
                        }, true)
                    end
                    rebuilt[job] = { skill }
                end
            end
        end
    end

    JobSkills = rebuilt
    RegistryVersion = RegistryVersion + 1
    local count = 0
    for _ in pairs(Registry) do count = count + 1 end
    debugPrint('Registry refreshed with %s skills.', count)
end

local function resolveSubject(subject)
    local player, sourceId, citizenid

    if type(subject) == 'number' then
        sourceId = math.floor(subject)
        player = Node7Core.Functions.GetPlayer(sourceId)
    elseif type(subject) == 'string' then
        local numeric = tonumber(subject)
        if numeric then
            sourceId = math.floor(numeric)
            player = Node7Core.Functions.GetPlayer(sourceId)
        end
        if not player then
            citizenid = subject
            player = Node7Core.Functions.GetPlayerByCitizenId(citizenid)
            if player and player.PlayerData then sourceId = player.PlayerData.source end
        end
    end

    if player and player.PlayerData then
        citizenid = player.PlayerData.citizenid
        sourceId = player.PlayerData.source or sourceId
    end

    if type(citizenid) ~= 'string' or citizenid == '' then
        return nil, nil, nil, 'player_or_citizenid_not_found'
    end
    return player, citizenid, tonumber(sourceId), nil
end

local function loadCitizenSkills(citizenid, force)
    waitForDatabase()
    if Loaded[citizenid] and not force then return Cache[citizenid] or {} end

    local rows = MySQL.query.await(([[
        SELECT `skill_name`, `xp`, `action_count`, `last_reason`, `last_gain`, `updated_at`
        FROM `%s` WHERE `citizenid` = ?
    ]]):format(tableName), { citizenid }) or {}

    local skills, stats = {}, {}
    for _, row in ipairs(rows) do
        local skill = Node7Skills.NormalizeKey(row.skill_name)
        if skill then
            skills[skill] = math.max(0, math.floor(tonumber(row.xp) or 0))
            stats[skill] = {
                actions = math.max(0, math.floor(tonumber(row.action_count) or 0)),
                lastReason = row.last_reason and tostring(row.last_reason) or nil,
                lastGain = math.floor(tonumber(row.last_gain) or 0),
                updatedAt = row.updated_at and tostring(row.updated_at) or nil
            }
        end
    end

    local limit = math.max(1, math.min(50, math.floor(tonumber(Config.Database.ActivityLimit) or 20)))
    local activity = MySQL.query.await(([[
        SELECT `skill_name`, `delta`, `new_xp`, `reason`, `created_at`
        FROM `%s` WHERE `citizenid` = ? ORDER BY `id` DESC LIMIT %d
    ]]):format(activityTableName, limit), { citizenid }) or {}

    Cache[citizenid] = skills
    SkillStats[citizenid] = stats
    ActivityCache[citizenid] = activity
    Loaded[citizenid] = true
    return skills
end

local function currentJobData(player)
    local job = player and player.PlayerData and player.PlayerData.job or nil
    if type(job) ~= 'table' then return nil end
    local name = Node7Skills.NormalizeKey(job.name)
    if not name then return nil end

    return {
        name = name,
        label = tostring(job.label or name:gsub('_', ' ')),
        onduty = job.onduty == true,
        grade = copy(job.grade or {})
    }
end

local function unlockViews(entries, level)
    local result = {}
    for _, entry in ipairs(entries or {}) do
        result[#result + 1] = {
            id = entry.id,
            skill = entry.skill,
            type = entry.type,
            level = entry.level,
            label = entry.label,
            description = entry.description,
            unlocked = level >= entry.level
        }
    end
    return result
end

local function buildSkillView(skillName, xp, currentSet, stats)
    local definition = Registry[skillName]
    if not definition then return nil end

    local progress = Node7Skills.ProgressFromXP(xp, definition)
    local perks = unlockViews(definition.perks, progress.level)
    local certifications = unlockViews(definition.certifications, progress.level)
    local nextUnlock

    for _, entry in ipairs(perks) do
        if not entry.unlocked and (not nextUnlock or entry.level < nextUnlock.level) then nextUnlock = entry end
    end
    for _, entry in ipairs(certifications) do
        if not entry.unlocked and (not nextUnlock or entry.level < nextUnlock.level) then nextUnlock = entry end
    end

    stats = stats or {}
    return {
        name = skillName,
        label = definition.label,
        short = definition.short,
        description = definition.description,
        category = definition.category,
        order = definition.order,
        currentJob = currentSet[skillName] == true,
        xp = progress.xp,
        level = progress.level,
        maxLevel = progress.maxLevel,
        rank = progress.rank,
        modifier = progress.modifier,
        currentLevelXP = progress.currentLevelXP,
        nextLevelXP = progress.nextLevelXP,
        xpIntoLevel = progress.xpIntoLevel,
        xpForNextLevel = progress.xpForNextLevel,
        progress = progress.progress,
        isMaxLevel = progress.isMaxLevel,
        actions = math.max(0, math.floor(tonumber(stats.actions) or 0)),
        lastReason = stats.lastReason,
        lastGain = math.floor(tonumber(stats.lastGain) or 0),
        updatedAt = stats.updatedAt,
        perks = perks,
        certifications = certifications,
        nextUnlock = nextUnlock and copy(nextUnlock) or nil
    }
end

local function buildCategories()
    local result = {}
    for name, data in pairs(Config.SkillCategories or {}) do
        result[#result + 1] = {
            name = Node7Skills.NormalizeKey(name) or 'general',
            label = tostring((type(data) == 'table' and data.label) or name),
            order = tonumber(type(data) == 'table' and data.order) or 999
        }
    end
    table.sort(result, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.label < b.label
    end)
    return result
end

local function buildSummary(skills)
    local summary = {
        totalXP = 0,
        totalLevels = 0,
        averageLevel = 0,
        masteredSkills = 0,
        totalActions = 0,
        unlockedPerks = 0,
        totalPerks = 0,
        unlockedCertifications = 0,
        totalCertifications = 0
    }

    for _, skill in ipairs(skills) do
        summary.totalXP = summary.totalXP + skill.xp
        summary.totalLevels = summary.totalLevels + skill.level
        summary.totalActions = summary.totalActions + skill.actions
        if skill.isMaxLevel then summary.masteredSkills = summary.masteredSkills + 1 end
        for _, perk in ipairs(skill.perks) do
            summary.totalPerks = summary.totalPerks + 1
            if perk.unlocked then summary.unlockedPerks = summary.unlockedPerks + 1 end
        end
        for _, certification in ipairs(skill.certifications) do
            summary.totalCertifications = summary.totalCertifications + 1
            if certification.unlocked then summary.unlockedCertifications = summary.unlockedCertifications + 1 end
        end
    end

    if #skills > 0 then summary.averageLevel = math.floor((summary.totalLevels / #skills) * 10 + 0.5) / 10 end
    return summary
end

local function buildActivity(citizenid)
    local result = {}
    for _, row in ipairs(ActivityCache[citizenid] or {}) do
        local skillName = Node7Skills.NormalizeKey(row.skill_name)
        local definition = skillName and Registry[skillName] or nil
        result[#result + 1] = {
            skill = skillName or tostring(row.skill_name or 'unknown'),
            label = definition and definition.label or tostring(row.skill_name or 'Unknown'),
            short = definition and definition.short or 'SKL',
            delta = math.floor(tonumber(row.delta) or 0),
            newXP = math.max(0, math.floor(tonumber(row.new_xp) or 0)),
            reason = tostring(row.reason or 'unspecified'),
            createdAt = row.created_at and tostring(row.created_at) or nil
        }
    end
    return result
end

local function buildSnapshot(sourceId)
    local player, citizenid = resolveSubject(sourceId)
    if not player or not citizenid then return nil end

    local stored = loadCitizenSkills(citizenid)
    local stats = SkillStats[citizenid] or {}
    local job = currentJobData(player)
    local assigned = job and copy(JobSkills[job.name] or {}) or {}
    local currentSet = {}
    for _, skill in ipairs(assigned) do currentSet[skill] = true end

    local names, seen = {}, {}
    local function addName(skill)
        if Registry[skill] and not seen[skill] then
            seen[skill] = true
            names[#names + 1] = skill
        end
    end

    if Config.UI.ShowAllRegistered ~= false then
        for skill in pairs(Registry) do addName(skill) end
    else
        for skill, xp in pairs(stored) do if xp > 0 then addName(skill) end end
    end
    if Config.UI.ShowCurrentJobSkills ~= false then
        for _, skill in ipairs(assigned) do addName(skill) end
    end

    local skills = {}
    for _, skill in ipairs(names) do
        local view = buildSkillView(skill, stored[skill] or 0, currentSet, stats[skill])
        if view then skills[#skills + 1] = view end
    end

    table.sort(skills, function(a, b)
        if a.currentJob ~= b.currentJob then return a.currentJob end
        if a.order ~= b.order then return a.order < b.order end
        return a.label < b.label
    end)

    return {
        version = RegistryVersion,
        citizenid = citizenid,
        currentJob = job,
        currentJobSkills = assigned,
        primarySkill = assigned[1],
        skills = skills,
        categories = buildCategories(),
        summary = buildSummary(skills),
        activity = buildActivity(citizenid),
        settings = {
            title = Config.UI.Title,
            subtitle = Config.UI.Subtitle,
            menuTitle = Config.UI.MenuTitle,
            menuSubtitle = Config.UI.MenuSubtitle,
            command = Config.Command,
            hudCommand = Config.HudCommand,
            maxVisibleRows = Config.UI.MaxVisibleRows,
            preferences = copy(Config.UI.Preferences or {})
        }
    }
end

local function syncPlayer(sourceId, change)
    sourceId = tonumber(sourceId)
    local player = sourceId and Node7Core.Functions.GetPlayer(sourceId) or nil
    if not player then return false end
    local citizenid = player.PlayerData and player.PlayerData.citizenid
    if citizenid then SourceCitizen[sourceId] = citizenid end

    local snapshot = buildSnapshot(sourceId)
    if not snapshot then return false end
    TriggerClientEvent('node7-skills:client:sync', sourceId, snapshot, change)
    return true
end

local function syncOnlinePlayers()
    for _, sourceId in ipairs(Node7Core.Functions.GetPlayers()) do syncPlayer(sourceId) end
end

local function validateSkill(skillName)
    local skill = Node7Skills.NormalizeKey(skillName)
    if not skill or not Registry[skill] then return nil, 'skill_not_registered' end
    return skill, nil
end

local function sanitizeReason(reason)
    return tostring(reason or 'unspecified'):sub(1, 96)
end

local function persistDelta(citizenid, skill, delta, reason, countAction)
    local actionIncrement = countAction and 1 or 0
    MySQL.update.await(([[
        INSERT INTO `%s` (`citizenid`, `skill_name`, `xp`, `action_count`, `last_reason`, `last_gain`)
        VALUES (?, ?, LEAST(2147483647, GREATEST(0, ?)), ?, ?, ?)
        ON DUPLICATE KEY UPDATE
            `xp` = LEAST(2147483647, GREATEST(0, CAST(`xp` AS SIGNED) + ?)),
            `action_count` = `action_count` + ?,
            `last_reason` = ?,
            `last_gain` = ?,
            `updated_at` = CURRENT_TIMESTAMP
    ]]):format(tableName), {
        citizenid, skill, delta, actionIncrement, reason, delta,
        delta, actionIncrement, reason, delta
    })

    local rows = MySQL.query.await(([[
        SELECT `xp`, `action_count`, `last_reason`, `last_gain`, `updated_at`
        FROM `%s` WHERE `citizenid` = ? AND `skill_name` = ? LIMIT 1
    ]]):format(tableName), { citizenid, skill }) or {}
    return rows[1] or { xp = 0, action_count = 0, last_reason = reason, last_gain = delta }
end

local function persistSet(citizenid, skill, xp, reason, delta)
    MySQL.update.await(([[
        INSERT INTO `%s` (`citizenid`, `skill_name`, `xp`, `last_reason`, `last_gain`)
        VALUES (?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE
            `xp` = ?,
            `last_reason` = ?,
            `last_gain` = ?,
            `updated_at` = CURRENT_TIMESTAMP
    ]]):format(tableName), { citizenid, skill, xp, reason, delta, xp, reason, delta })

    local rows = MySQL.query.await(([[
        SELECT `xp`, `action_count`, `last_reason`, `last_gain`, `updated_at`
        FROM `%s` WHERE `citizenid` = ? AND `skill_name` = ? LIMIT 1
    ]]):format(tableName), { citizenid, skill }) or {}
    return rows[1] or { xp = xp, action_count = 0, last_reason = reason, last_gain = delta }
end

local function cachePersistedRow(citizenid, skill, row)
    Cache[citizenid] = Cache[citizenid] or {}
    SkillStats[citizenid] = SkillStats[citizenid] or {}
    Cache[citizenid][skill] = math.max(0, math.floor(tonumber(row.xp) or 0))
    SkillStats[citizenid][skill] = {
        actions = math.max(0, math.floor(tonumber(row.action_count) or 0)),
        lastReason = row.last_reason and tostring(row.last_reason) or nil,
        lastGain = math.floor(tonumber(row.last_gain) or 0),
        updatedAt = row.updated_at and tostring(row.updated_at) or nil
    }
    return Cache[citizenid][skill]
end

local function logActivity(citizenid, skill, delta, newXP, reason)
    if delta == 0 then return end
    MySQL.insert.await(([[
        INSERT INTO `%s` (`citizenid`, `skill_name`, `delta`, `new_xp`, `reason`)
        VALUES (?, ?, ?, ?, ?)
    ]]):format(activityTableName), { citizenid, skill, delta, newXP, reason })

    ActivityCache[citizenid] = ActivityCache[citizenid] or {}
    table.insert(ActivityCache[citizenid], 1, {
        skill_name = skill,
        delta = delta,
        new_xp = newXP,
        reason = reason,
        created_at = os.date('!%Y-%m-%dT%H:%M:%SZ')
    })
    local limit = math.max(1, math.min(50, math.floor(tonumber(Config.Database.ActivityLimit) or 20)))
    while #ActivityCache[citizenid] > limit do table.remove(ActivityCache[citizenid]) end
end

local function emitChange(sourceId, citizenid, skill, oldXP, newXP, reason)
    local definition = Registry[skill]
    local oldProgress = Node7Skills.ProgressFromXP(oldXP, definition)
    local newProgress = Node7Skills.ProgressFromXP(newXP, definition)
    local delta = newXP - oldXP
    local levelUp = newProgress.level > oldProgress.level

    local change = {
        skill = skill,
        label = definition.label,
        delta = delta,
        oldXP = oldXP,
        newXP = newXP,
        oldLevel = oldProgress.level,
        newLevel = newProgress.level,
        levelUp = levelUp,
        reason = reason,
        show = (delta ~= 0 and Config.UI.AutoShowOnGain == true) or (levelUp and Config.UI.AutoShowOnLevelUp == true),
        autoHideMs = tonumber(Config.UI.AutoHideMs) or 5000
    }

    TriggerEvent('node7-skills:server:xpChanged', sourceId, citizenid, skill, delta, newXP, newProgress.level, reason)
    if levelUp then
        TriggerEvent('node7-skills:server:levelUp', sourceId, citizenid, skill, newProgress.level, oldProgress.level)
        if sourceId and Config.Notifications.LevelUp ~= false then
            Node7Core.Functions.Notify(sourceId, {
                title = 'SKILL LEVEL UP',
                description = ('%s reached level %s.'):format(definition.label, newProgress.level),
                type = 'success',
                duration = 5000
            })
        end
    elseif sourceId and Config.Notifications.XPChanged == true and delta ~= 0 then
        Node7Core.Functions.Notify(sourceId, {
            title = definition.label:upper(),
            description = ('%+d XP'):format(delta),
            type = delta > 0 and 'success' or 'error',
            duration = 3000
        })
    end

    if sourceId then syncPlayer(sourceId, change) end
    return change
end

local function addXP(subject, skillName, amount, reason)
    waitForDatabase()
    local skill, skillError = validateSkill(skillName)
    if not skill then return false, skillError end

    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return false, 'amount_must_be_positive' end
    if amount > (tonumber(Config.Security.MaxXPChangePerCall) or 1000000) then return false, 'amount_exceeds_limit' end

    local _, citizenid, sourceId, subjectError = resolveSubject(subject)
    if not citizenid then return false, subjectError end
    local oldXP = loadCitizenSkills(citizenid)[skill] or 0
    reason = sanitizeReason(reason)
    local row = persistDelta(citizenid, skill, amount, reason, true)
    local newXP = cachePersistedRow(citizenid, skill, row)
    logActivity(citizenid, skill, newXP - oldXP, newXP, reason)
    emitChange(sourceId, citizenid, skill, oldXP, newXP, reason)
    return true, buildSkillView(skill, newXP, {}, SkillStats[citizenid][skill])
end

local function removeXP(subject, skillName, amount, reason)
    waitForDatabase()
    local skill, skillError = validateSkill(skillName)
    if not skill then return false, skillError end

    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return false, 'amount_must_be_positive' end
    if amount > (tonumber(Config.Security.MaxXPChangePerCall) or 1000000) then return false, 'amount_exceeds_limit' end

    local _, citizenid, sourceId, subjectError = resolveSubject(subject)
    if not citizenid then return false, subjectError end
    local oldXP = loadCitizenSkills(citizenid)[skill] or 0
    reason = sanitizeReason(reason)
    local row = persistDelta(citizenid, skill, -amount, reason, false)
    local newXP = cachePersistedRow(citizenid, skill, row)
    logActivity(citizenid, skill, newXP - oldXP, newXP, reason)
    emitChange(sourceId, citizenid, skill, oldXP, newXP, reason)
    return true, buildSkillView(skill, newXP, {}, SkillStats[citizenid][skill])
end

local function setXP(subject, skillName, amount, reason)
    waitForDatabase()
    local skill, skillError = validateSkill(skillName)
    if not skill then return false, skillError end

    amount = math.max(0, math.floor(tonumber(amount) or 0))
    if amount > 2147483647 then amount = 2147483647 end

    local _, citizenid, sourceId, subjectError = resolveSubject(subject)
    if not citizenid then return false, subjectError end
    local oldXP = loadCitizenSkills(citizenid)[skill] or 0
    reason = sanitizeReason(reason)
    local row = persistSet(citizenid, skill, amount, reason, amount - oldXP)
    local newXP = cachePersistedRow(citizenid, skill, row)
    logActivity(citizenid, skill, newXP - oldXP, newXP, reason)
    emitChange(sourceId, citizenid, skill, oldXP, newXP, reason)
    return true, buildSkillView(skill, newXP, {}, SkillStats[citizenid][skill])
end

local function resetSkill(subject, skillName, reason)
    return setXP(subject, skillName, 0, reason or 'skill_reset')
end

local function getSkill(subject, skillName)
    waitForDatabase()
    local skill, skillError = validateSkill(skillName)
    if not skill then return nil, skillError end

    local _, citizenid, _, subjectError = resolveSubject(subject)
    if not citizenid then return nil, subjectError end
    local xp = loadCitizenSkills(citizenid)[skill] or 0
    return buildSkillView(skill, xp, {}, (SkillStats[citizenid] or {})[skill])
end

local function getSkills(subject)
    waitForDatabase()
    local player, citizenid, sourceId, subjectError = resolveSubject(subject)
    if not citizenid then return nil, subjectError end
    if player and sourceId then return buildSnapshot(sourceId) end

    local stored = loadCitizenSkills(citizenid)
    local stats = SkillStats[citizenid] or {}
    local skills = {}
    for skill in pairs(Registry) do
        local view = buildSkillView(skill, stored[skill] or 0, {}, stats[skill])
        if view then skills[#skills + 1] = view end
    end
    table.sort(skills, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.label < b.label
    end)
    return {
        citizenid = citizenid,
        skills = skills,
        categories = buildCategories(),
        summary = buildSummary(skills),
        activity = buildActivity(citizenid),
        currentJob = nil,
        currentJobSkills = {}
    }
end

local function hasLevel(subject, skillName, requiredLevel)
    local skill, err = getSkill(subject, skillName)
    if not skill then return false, err end
    return skill.level >= math.max(1, math.floor(tonumber(requiredLevel) or 1)), skill
end

local function getModifier(subject, skillName)
    local skill, err = getSkill(subject, skillName)
    if not skill then return nil, err end
    return skill.modifier, skill
end

local function hasUnlock(subject, skillName, unlockId, field)
    local skill, err = getSkill(subject, skillName)
    if not skill then return false, err end
    local id = Node7Skills.NormalizeKey(unlockId)
    if not id then return false, 'invalid_unlock' end
    for _, unlock in ipairs(skill[field] or {}) do
        if unlock.id == id then return unlock.unlocked == true, unlock, skill end
    end
    return false, 'unlock_not_registered', skill
end

local function hasPerk(subject, skillName, perkId)
    return hasUnlock(subject, skillName, perkId, 'perks')
end

local function hasCertification(subject, skillName, certificationId)
    return hasUnlock(subject, skillName, certificationId, 'certifications')
end

local function getUnlocked(subject, skillName, field)
    local skill, err = getSkill(subject, skillName)
    if not skill then return nil, err end
    local unlocked = {}
    for _, entry in ipairs(skill[field] or {}) do if entry.unlocked then unlocked[#unlocked + 1] = copy(entry) end end
    return unlocked, skill
end

local function getJobSkills(jobName)
    local job = Node7Skills.NormalizeKey(jobName)
    if not job then return nil, 'invalid_job' end
    return copy(JobSkills[job] or {})
end

local function getPrimaryJobSkill(subject)
    local player, _, _, err = resolveSubject(subject)
    if not player then return nil, err end
    local job = currentJobData(player)
    if not job then return nil, 'job_not_found' end
    local assigned = JobSkills[job.name] or {}
    return assigned[1], copy(assigned), job
end

local function addJobXP(subject, amount, reason, requestedSkill)
    local primary, assigned, job = getPrimaryJobSkill(subject)
    if not primary then return false, assigned end

    local skill = requestedSkill and Node7Skills.NormalizeKey(requestedSkill) or primary
    local allowed = false
    for _, assignedSkill in ipairs(assigned) do
        if assignedSkill == skill then allowed = true break end
    end
    if not allowed then return false, 'skill_not_assigned_to_current_job' end
    return addXP(subject, skill, amount, reason or ('job:' .. job.name))
end

local function registerSkill(name, data)
    local skill = Node7Skills.NormalizeKey(name)
    if not skill or type(data) ~= 'table' then return false, 'invalid_skill' end
    RuntimeDefinitions[skill] = copy(data)
    buildRegistry()
    TriggerClientEvent('node7-skills:client:registryChanged', -1, RegistryVersion)
    syncOnlinePlayers()
    return true, copy(Registry[skill])
end

local function registerJobSkill(jobName, skillName, skillData)
    local ok, result = assignJobSkillInternal(jobName, skillName, skillData, true)
    if ok then
        buildRegistry()
        TriggerClientEvent('node7-skills:client:registryChanged', -1, RegistryVersion)
        syncOnlinePlayers()
    end
    return ok, result
end

local function registerJobSkills(jobName, skills)
    if type(skills) ~= 'table' then return false, 'skills_must_be_table' end
    for _, entry in ipairs(skills) do
        local ok, err
        if type(entry) == 'table' then
            ok, err = assignJobSkillInternal(jobName, entry.name, entry, true)
        else
            ok, err = assignJobSkillInternal(jobName, entry, nil, true)
        end
        if not ok then return false, err end
    end
    buildRegistry()
    TriggerClientEvent('node7-skills:client:registryChanged', -1, RegistryVersion)
    syncOnlinePlayers()
    return true, getJobSkills(jobName)
end

local function refreshJobs()
    buildRegistry()
    TriggerClientEvent('node7-skills:client:registryChanged', -1, RegistryVersion)
    syncOnlinePlayers()
    return true
end

local function isAdmin(sourceId, commandName)
    if sourceId == 0 then return true end
    if IsPlayerAceAllowed(sourceId, 'command.' .. commandName) then return true end
    return Node7Core.Functions.HasPermission(sourceId, 'admin') == true
end

local function adminNotify(sourceId, description, notificationType)
    if sourceId == 0 then print('[node7-skills] ' .. description) return end
    Node7Core.Functions.Notify(sourceId, {
        title = 'NODE7 SKILLS',
        description = description,
        type = notificationType or 'info',
        duration = 5000
    })
end

local function registerAdminCommands()
    if Config.Admin.Enabled == false then return end

    RegisterCommand(Config.Admin.AddXPCommand, function(sourceId, args)
        if not isAdmin(sourceId, Config.Admin.AddXPCommand) then return adminNotify(sourceId, 'You do not have permission.', 'error') end
        local target, skill, amount = tonumber(args[1]), args[2], tonumber(args[3])
        if not target or not skill or not amount then
            return adminNotify(sourceId, ('Usage: /%s [server id] [skill] [amount]'):format(Config.Admin.AddXPCommand), 'error')
        end
        local ok, result = addXP(target, skill, amount, ('admin:%s'):format(sourceId))
        if not ok then return adminNotify(sourceId, tostring(result), 'error') end
        adminNotify(sourceId, ('Added %s XP to %s for player %s.'):format(amount, result.label, target), 'success')
    end, false)

    RegisterCommand(Config.Admin.SetXPCommand, function(sourceId, args)
        if not isAdmin(sourceId, Config.Admin.SetXPCommand) then return adminNotify(sourceId, 'You do not have permission.', 'error') end
        local target, skill, amount = tonumber(args[1]), args[2], tonumber(args[3])
        if not target or not skill or amount == nil then
            return adminNotify(sourceId, ('Usage: /%s [server id] [skill] [xp]'):format(Config.Admin.SetXPCommand), 'error')
        end
        local ok, result = setXP(target, skill, amount, ('admin:%s'):format(sourceId))
        if not ok then return adminNotify(sourceId, tostring(result), 'error') end
        adminNotify(sourceId, ('Set %s to %s XP for player %s.'):format(result.label, result.xp, target), 'success')
    end, false)

    RegisterCommand(Config.Admin.ResetCommand, function(sourceId, args)
        if not isAdmin(sourceId, Config.Admin.ResetCommand) then return adminNotify(sourceId, 'You do not have permission.', 'error') end
        local target, skill = tonumber(args[1]), args[2]
        if not target or not skill then
            return adminNotify(sourceId, ('Usage: /%s [server id] [skill]'):format(Config.Admin.ResetCommand), 'error')
        end
        local ok, result = resetSkill(target, skill, ('admin-reset:%s'):format(sourceId))
        if not ok then return adminNotify(sourceId, tostring(result), 'error') end
        adminNotify(sourceId, ('Reset %s for player %s.'):format(result.label, target), 'success')
    end, false)
end

Node7Core.Functions.CreateCallback('node7-skills:server:getSnapshot', function(sourceId, callback)
    callback(buildSnapshot(sourceId))
end)

RegisterNetEvent('node7-skills:server:requestSync', function()
    local sourceId = source
    local now = GetGameTimer()
    local last = RequestCooldowns[sourceId] or 0
    if now - last < (tonumber(Config.Security.RequestCooldownMs) or 1000) then return end
    RequestCooldowns[sourceId] = now
    syncPlayer(sourceId)
end)

AddEventHandler('Node7Core:Server:PlayerLoaded', function(player)
    local sourceId = player and player.PlayerData and player.PlayerData.source
    local citizenid = player and player.PlayerData and player.PlayerData.citizenid
    if not sourceId or not citizenid then return end
    SourceCitizen[sourceId] = citizenid
    CreateThread(function()
        waitForDatabase()
        loadCitizenSkills(citizenid, true)
        syncPlayer(sourceId)
    end)
end)

local function clearSource(sourceId)
    local citizenid = SourceCitizen[sourceId]
    if citizenid then
        Cache[citizenid] = nil
        SkillStats[citizenid] = nil
        ActivityCache[citizenid] = nil
        Loaded[citizenid] = nil
    end
    SourceCitizen[sourceId] = nil
    RequestCooldowns[sourceId] = nil
end

AddEventHandler('Node7Core:Server:OnPlayerUnload', function(sourceId)
    clearSource(tonumber(sourceId))
end)

AddEventHandler('Node7Core:Server:OnJobUpdate', function(sourceId)
    buildRegistry()
    syncPlayer(sourceId)
end)

AddEventHandler('Node7Core:Server:UpdateObject', function()
    refreshJobs()
end)

AddEventHandler('playerDropped', function()
    clearSource(source)
end)

exports('RegisterSkill', registerSkill)
exports('RegisterJobSkill', registerJobSkill)
exports('RegisterJobSkills', registerJobSkills)
exports('RefreshJobs', refreshJobs)
exports('GetJobSkills', getJobSkills)
exports('GetPrimaryJobSkill', getPrimaryJobSkill)
exports('AddJobXP', addJobXP)
exports('AddXP', addXP)
exports('RemoveXP', removeXP)
exports('SetXP', setXP)
exports('ResetSkill', resetSkill)
exports('GetSkill', getSkill)
exports('GetSkills', getSkills)
exports('HasLevel', hasLevel)
exports('GetModifier', getModifier)
exports('HasPerk', hasPerk)
exports('HasCertification', hasCertification)
exports('GetUnlockedPerks', function(subject, skillName) return getUnlocked(subject, skillName, 'perks') end)
exports('GetUnlockedCertifications', function(subject, skillName) return getUnlocked(subject, skillName, 'certifications') end)
exports('SyncPlayer', syncPlayer)

MySQL.ready(function()
    ensureDatabase()
    buildRegistry()
    DatabaseReady = true
    registerAdminCommands()

    CreateThread(function()
        Wait(500)
        for _, sourceId in ipairs(Node7Core.Functions.GetPlayers()) do
            local player = Node7Core.Functions.GetPlayer(sourceId)
            local citizenid = player and player.PlayerData and player.PlayerData.citizenid
            if citizenid then
                SourceCitizen[sourceId] = citizenid
                loadCitizenSkills(citizenid, true)
            end
            syncPlayer(sourceId)
        end
    end)

    print(('[node7-skills] Started with `%s` and `%s`.'):format(tableName, activityTableName))
end)
