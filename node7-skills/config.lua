Config = Config or {}

Config.Debug = false

-- /skills opens the full interactive menu. /skillhud only toggles the passive HUD.
Config.Command = 'skills'
Config.HudCommand = 'skillhud'

-- RegisterKeyMapping is guarded because older RedM artifacts do not expose it.
Config.KeyMapping = {
    Enabled = true,
    DefaultKey = 'K'
}

Config.Controller = {
    Enabled = true,
    Group = 0,
    Controls = {
        up = 0x6319DB71,
        down = 0x05CA7C52,
        left = 0xA65EBAB4,
        right = 0xDEB34313,
        accept = 0xC7B5340A,
        back = 0x156F7119
    }
}

Config.Database = {
    Table = 'node7_skills',
    ActivityTable = 'node7_skill_activity',
    AutoCreateTable = true,
    ActivityLimit = 20
}

Config.Progression = {
    MaxLevel = 100,
    BaseXP = 100,
    Growth = 1.55
}

Config.DefaultRanks = {
    { level = 1, label = 'Novice' },
    { level = 10, label = 'Apprentice' },
    { level = 25, label = 'Skilled' },
    { level = 50, label = 'Expert' },
    { level = 75, label = 'Master' },
    { level = 100, label = 'Legend' }
}

Config.DefaultSkill = {
    description = 'Job experience and practical ability.',
    category = 'general',
    maxLevel = Config.Progression.MaxLevel,
    baseXP = Config.Progression.BaseXP,
    growth = Config.Progression.Growth,
    modifier = {
        perLevel = 0.005,
        maximum = 1.50
    },
    ranks = Config.DefaultRanks
}

Config.SkillCategories = {
    law = { label = 'Law', order = 10 },
    health = { label = 'Health', order = 20 },
    resources = { label = 'Resources', order = 30 },
    agriculture = { label = 'Agriculture', order = 40 },
    outdoors = { label = 'Outdoors', order = 50 },
    transport = { label = 'Transport', order = 60 },
    animals = { label = 'Animals', order = 70 },
    civic = { label = 'Civic Work', order = 80 },
    general = { label = 'General', order = 999 }
}

Config.UI = {
    Title = 'NODE7 SKILLS',
    Subtitle = 'JOB PROFICIENCY',
    MenuTitle = 'PROFESSION DEVELOPMENT',
    MenuSubtitle = 'NODE7 SKILLS',
    ShowAllRegistered = true,
    ShowCurrentJobSkills = true,
    AutoShowOnGain = true,
    AutoShowOnLevelUp = true,
    AutoHideMs = 5000,
    MaxVisibleRows = 8,
    Preferences = {
        HudEnabled = true,
        HudScale = 1.0,
        HudOpacity = 0.90,
        CompactHud = false,
        ReducedMotion = false
    }
}

Config.Notifications = {
    LevelUp = true,
    XPChanged = false
}

Config.Security = {
    MaxXPChangePerCall = 1000000,
    RequestCooldownMs = 1000
}

Config.Admin = {
    Enabled = true,
    AddXPCommand = 'skilladdxp',
    SetXPCommand = 'skillsetxp',
    ResetCommand = 'skillreset'
}

Config.AutoRegisterJobs = true
Config.ExcludedJobs = {
    unemployed = true
}

-- Perks and certifications unlock automatically at their configured levels.
-- Job resources can check them through HasPerk and HasCertification exports.
Config.SkillDefinitions = {
    law_enforcement = {
        label = 'Law Enforcement', short = 'LAW', order = 10, category = 'law',
        description = 'Patrol work, arrests, investigations, and public safety.',
        perks = {
            { id = 'field_training', level = 5, label = 'Field Training', description = 'Recognized competence in routine patrol work.' },
            { id = 'investigator', level = 25, label = 'Investigator', description = 'Advanced experience for evidence and investigation systems.' },
            { id = 'command_presence', level = 50, label = 'Command Presence', description = 'Master-level law enforcement proficiency.' }
        },
        certifications = {
            { id = 'deputy_qualified', level = 10, label = 'Qualified Deputy', description = 'Eligible for standard departmental duties.' },
            { id = 'senior_officer', level = 50, label = 'Senior Officer', description = 'Eligible for advanced departmental duties.' }
        }
    },
    medicine = {
        label = 'Medicine', short = 'MED', order = 20, category = 'health',
        description = 'Emergency care, treatment, surgery, and field medicine.',
        perks = {
            { id = 'steady_hands', level = 5, label = 'Steady Hands', description = 'Basic treatment proficiency milestone.' },
            { id = 'field_surgeon', level = 25, label = 'Field Surgeon', description = 'Advanced medical proficiency milestone.' },
            { id = 'chief_physician', level = 50, label = 'Chief Physician', description = 'Master-level medical proficiency.' }
        },
        certifications = {
            { id = 'medical_license', level = 10, label = 'Medical Licence', description = 'Qualified for standard medical work.' },
            { id = 'advanced_practice', level = 50, label = 'Advanced Practice', description = 'Qualified for advanced medical work.' }
        }
    },
    lumberjacking = { label = 'Lumberjacking', short = 'LMB', order = 30, category = 'resources', description = 'Tree felling, timber preparation, and forestry work.' },
    mining = { label = 'Mining', short = 'MIN', order = 40, category = 'resources', description = 'Prospecting, extraction, and ore handling.' },
    farming = { label = 'Farming', short = 'FRM', order = 50, category = 'agriculture', description = 'Crop care, harvesting, and agricultural production.' },
    ranching = { label = 'Ranching', short = 'RCH', order = 60, category = 'agriculture', description = 'Livestock care, ranch work, and animal handling.' },
    fishing = { label = 'Fishing', short = 'FSH', order = 70, category = 'outdoors', description = 'Fishing, catch handling, and watercraft work.' },
    hunting = { label = 'Hunting', short = 'HNT', order = 80, category = 'outdoors', description = 'Tracking, hunting, harvesting, and wilderness knowledge.' },
    freight = { label = 'Freight Handling', short = 'FRT', order = 90, category = 'transport', description = 'Wagon handling, cargo transport, and delivery work.' },
    courier = { label = 'Courier', short = 'PST', order = 100, category = 'transport', description = 'Mail routes, timed deliveries, and secure transport.' },
    horsemanship = { label = 'Horsemanship', short = 'HRS', order = 110, category = 'animals', description = 'Horse care, stable work, training, and handling.' },
    labor = { label = 'Town Labor', short = 'LBR', order = 120, category = 'civic', description = 'Construction, repairs, maintenance, and civic work.' },
    railroading = { label = 'Railroading', short = 'RRL', order = 130, category = 'transport', description = 'Rail operations, cargo, passenger service, and train handling.' }
}

Config.JobSkillMap = {
    vallaw = { 'law_enforcement' },
    rholaw = { 'law_enforcement' },
    blklaw = { 'law_enforcement' },
    strlaw = { 'law_enforcement' },
    stdenlaw = { 'law_enforcement' },
    medic = { 'medicine' },
    lumberjack = { 'lumberjacking' },
    miner = { 'mining' },
    farmer = { 'farming' },
    ranchhand = { 'ranching' },
    fisherman = { 'fishing' },
    hunter = { 'hunting' },
    wagoner = { 'freight' },
    postal = { 'courier' },
    stablehand = { 'horsemanship' },
    townworker = { 'labor' },
    railroad = { 'railroading' }
}
