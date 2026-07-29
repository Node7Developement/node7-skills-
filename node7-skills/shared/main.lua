Node7Skills = Node7Skills or {}

local function deepCopy(value, seen)
    if type(value) ~= 'table' then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end

    local result = {}
    seen[value] = result
    for key, item in pairs(value) do
        result[deepCopy(key, seen)] = deepCopy(item, seen)
    end
    return result
end

local function deepMerge(target, source)
    target = type(target) == 'table' and target or {}
    if type(source) ~= 'table' then return target end

    for key, value in pairs(source) do
        if type(value) == 'table' and type(target[key]) == 'table' then
            deepMerge(target[key], value)
        else
            target[key] = deepCopy(value)
        end
    end

    return target
end

local function normalizeKey(value)
    if type(value) ~= 'string' then return nil end
    value = value:lower():gsub('^%s+', ''):gsub('%s+$', '')
    value = value:gsub('%s+', '_'):gsub('[^%w_%-]', '')
    value = value:gsub('^_+', ''):gsub('_+$', '')
    if value == '' then return nil end
    return value
end

local function clamp(value, minimum, maximum)
    value = tonumber(value) or minimum
    if value < minimum then return minimum end
    if value > maximum then return maximum end
    return value
end

local function shortCode(label)
    label = tostring(label or 'SKILL')
    local letters = {}
    for word in label:gmatch('[%w]+') do
        letters[#letters + 1] = word:sub(1, 1):upper()
        if #letters == 3 then break end
    end
    if #letters >= 2 then return table.concat(letters) end
    return label:gsub('[^%w]', ''):sub(1, 3):upper()
end

local function normalizeUnlocks(entries, skillName, skillLabel, kind)
    local result = {}

    if type(entries) ~= 'table' or #entries == 0 then
        if kind == 'perk' then
            entries = {
                { id = 'foundation', level = 5, label = 'Foundation', description = ('Basic %s proficiency milestone.'):format(skillLabel) },
                { id = 'advanced_practice', level = 25, label = 'Advanced Practice', description = ('Advanced %s proficiency milestone.'):format(skillLabel) },
                { id = 'mastery', level = 50, label = 'Mastery', description = ('Master-level %s proficiency milestone.'):format(skillLabel) }
            }
        else
            entries = {
                { id = 'qualified', level = 10, label = ('Qualified %s'):format(skillLabel), description = 'Standard profession certification.' },
                { id = 'master_certification', level = 50, label = ('Master %s'):format(skillLabel), description = 'Advanced profession certification.' }
            }
        end
    end

    for index, entry in ipairs(entries) do
        if type(entry) == 'table' then
            local id = normalizeKey(entry.id or entry.name or (kind .. '_' .. index))
            if id then
                result[#result + 1] = {
                    id = id,
                    skill = skillName,
                    type = kind,
                    level = math.max(1, math.floor(tonumber(entry.level) or 1)),
                    label = tostring(entry.label or id:gsub('_', ' ')),
                    description = tostring(entry.description or '')
                }
            end
        end
    end

    table.sort(result, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.label < b.label
    end)
    return result
end

function Node7Skills.DeepCopy(value)
    return deepCopy(value)
end

function Node7Skills.DeepMerge(target, source)
    return deepMerge(target, source)
end

function Node7Skills.NormalizeKey(value)
    return normalizeKey(value)
end

function Node7Skills.ShortCode(label)
    return shortCode(label)
end

function Node7Skills.NormalizeDefinition(name, data)
    local key = normalizeKey(name)
    if not key then return nil end

    local definition = deepCopy(Config.DefaultSkill or {})
    deepMerge(definition, data or {})

    definition.name = key
    definition.label = tostring(definition.label or key:gsub('_', ' '))
    definition.short = tostring(definition.short or shortCode(definition.label)):sub(1, 4):upper()
    definition.description = tostring(definition.description or Config.DefaultSkill.description or '')
    definition.category = normalizeKey(definition.category) or 'general'
    definition.maxLevel = math.max(1, math.floor(tonumber(definition.maxLevel) or Config.Progression.MaxLevel or 100))
    definition.baseXP = math.max(1, math.floor(tonumber(definition.baseXP) or Config.Progression.BaseXP or 100))
    definition.growth = math.max(1.0, tonumber(definition.growth) or Config.Progression.Growth or 1.55)
    definition.order = tonumber(definition.order) or 9999

    definition.modifier = definition.modifier or {}
    definition.modifier.perLevel = math.max(0, tonumber(definition.modifier.perLevel) or 0)
    definition.modifier.maximum = math.max(1.0, tonumber(definition.modifier.maximum) or 1.0)

    if type(definition.ranks) ~= 'table' or #definition.ranks == 0 then
        definition.ranks = deepCopy(Config.DefaultRanks or {})
    end
    table.sort(definition.ranks, function(a, b)
        return (tonumber(a.level) or 1) < (tonumber(b.level) or 1)
    end)

    definition.perks = normalizeUnlocks(definition.perks, key, definition.label, 'perk')
    definition.certifications = normalizeUnlocks(definition.certifications, key, definition.label, 'certification')
    return definition
end

function Node7Skills.XPForLevel(level, definition)
    definition = definition or Config.DefaultSkill
    level = math.max(1, math.floor(tonumber(level) or 1))
    if level <= 1 then return 0 end

    local baseXP = math.max(1, tonumber(definition.baseXP) or Config.Progression.BaseXP or 100)
    local growth = math.max(1.0, tonumber(definition.growth) or Config.Progression.Growth or 1.55)
    return math.floor(baseXP * ((level - 1) ^ growth))
end

function Node7Skills.LevelFromXP(xp, definition)
    definition = definition or Config.DefaultSkill
    xp = math.max(0, math.floor(tonumber(xp) or 0))
    local maximum = math.max(1, math.floor(tonumber(definition.maxLevel) or Config.Progression.MaxLevel or 100))

    local low, high = 1, maximum
    while low < high do
        local middle = math.floor((low + high + 1) / 2)
        if Node7Skills.XPForLevel(middle, definition) <= xp then
            low = middle
        else
            high = middle - 1
        end
    end
    return low
end

function Node7Skills.GetRank(level, definition)
    definition = definition or Config.DefaultSkill
    level = math.max(1, math.floor(tonumber(level) or 1))
    local rank = 'Novice'

    for _, entry in ipairs(definition.ranks or Config.DefaultRanks or {}) do
        if level >= (tonumber(entry.level) or 1) then
            rank = tostring(entry.label or rank)
        else
            break
        end
    end
    return rank
end

function Node7Skills.GetModifier(level, definition)
    definition = definition or Config.DefaultSkill
    level = math.max(1, math.floor(tonumber(level) or 1))
    local modifier = definition.modifier or {}
    local perLevel = math.max(0, tonumber(modifier.perLevel) or 0)
    local maximum = math.max(1.0, tonumber(modifier.maximum) or 1.0)
    return math.min(maximum, 1.0 + ((level - 1) * perLevel))
end

function Node7Skills.ProgressFromXP(xp, definition)
    definition = definition or Config.DefaultSkill
    xp = math.max(0, math.floor(tonumber(xp) or 0))

    local level = Node7Skills.LevelFromXP(xp, definition)
    local maxLevel = math.max(1, math.floor(tonumber(definition.maxLevel) or 100))
    local currentThreshold = Node7Skills.XPForLevel(level, definition)
    local nextThreshold = level >= maxLevel and currentThreshold or Node7Skills.XPForLevel(level + 1, definition)
    local needed = math.max(0, nextThreshold - currentThreshold)
    local intoLevel = math.max(0, xp - currentThreshold)
    local percent = level >= maxLevel and 100 or (needed > 0 and clamp((intoLevel / needed) * 100, 0, 100) or 0)

    return {
        xp = xp,
        level = level,
        maxLevel = maxLevel,
        rank = Node7Skills.GetRank(level, definition),
        modifier = Node7Skills.GetModifier(level, definition),
        currentLevelXP = currentThreshold,
        nextLevelXP = nextThreshold,
        xpIntoLevel = intoLevel,
        xpForNextLevel = needed,
        progress = percent,
        isMaxLevel = level >= maxLevel
    }
end
