local Node7Core = exports['node7-core']:GetCoreObject()

local Snapshot = nil
local MenuOpen = false
local PreviewOpen = false
local PreviewSkill = nil
local PreviewToken = 0
local Paused = false
local LoggedIn = false
local PreferenceKey = 'node7_skills_preferences'

local Preferences = {
    hudEnabled = Config.UI.Preferences.HudEnabled ~= false,
    hudScale = tonumber(Config.UI.Preferences.HudScale) or 1.0,
    hudOpacity = tonumber(Config.UI.Preferences.HudOpacity) or 0.90,
    compactHud = Config.UI.Preferences.CompactHud == true,
    reducedMotion = Config.UI.Preferences.ReducedMotion == true
}

local function debugPrint(message, ...)
    if not Config.Debug then return end
    print(('[node7-skills] ' .. message):format(...))
end

local function clamp(value, minimum, maximum)
    value = tonumber(value) or minimum
    if value < minimum then return minimum end
    if value > maximum then return maximum end
    return value
end

local function validatePreferences(value)
    value = type(value) == 'table' and value or {}
    return {
        hudEnabled = value.hudEnabled ~= false,
        hudScale = clamp(value.hudScale, 0.75, 1.35),
        hudOpacity = clamp(value.hudOpacity, 0.45, 1.0),
        compactHud = value.compactHud == true,
        reducedMotion = value.reducedMotion == true
    }
end

local function loadPreferences()
    local raw = GetResourceKvpString(PreferenceKey)
    if type(raw) ~= 'string' or raw == '' then
        Preferences = validatePreferences(Preferences)
        return
    end

    local ok, decoded = pcall(json.decode, raw)
    if ok and type(decoded) == 'table' then Preferences = validatePreferences(decoded) end
end

local function savePreferences()
    SetResourceKvp(PreferenceKey, json.encode(Preferences))
end

local function setFocus(state)
    SetNuiFocus(state == true, state == true)
    if type(SetNuiFocusKeepInput) == 'function' then SetNuiFocusKeepInput(false) end
end

local function sendState()
    SendNUIMessage({
        action = 'skills:state',
        menuOpen = MenuOpen,
        hudVisible = (Preferences.hudEnabled or PreviewOpen) and not MenuOpen,
        preview = PreviewOpen,
        previewSkill = PreviewSkill,
        paused = Paused,
        preferences = Preferences
    })
end

local function sendSnapshot(change)
    if not Snapshot then return end
    SendNUIMessage({
        action = 'skills:sync',
        snapshot = Snapshot,
        change = change,
        preferences = Preferences
    })
end

local function requestSync()
    if LoggedIn then TriggerServerEvent('node7-skills:server:requestSync') end
end

local function closeMenu()
    if not MenuOpen then return false end
    MenuOpen = false
    setFocus(false)
    sendState()
    return true
end

local function openMenu()
    if not LoggedIn or Paused then return false end
    MenuOpen = true
    PreviewOpen = false
    PreviewSkill = nil
    PreviewToken = PreviewToken + 1
    setFocus(true)
    requestSync()
    sendSnapshot()
    sendState()
    return true
end

local function toggleMenu()
    if MenuOpen then return closeMenu() end
    return openMenu()
end

local function setPaused(state)
    state = state == true
    if Paused == state then return end
    Paused = state
    if Paused and MenuOpen then
        MenuOpen = false
        setFocus(false)
    end
    SendNUIMessage({ action = 'skills:pause', paused = Paused })
    sendState()
end

local function showPreview(change)
    if MenuOpen or not change or change.show ~= true then return end

    PreviewToken = PreviewToken + 1
    local token = PreviewToken
    PreviewSkill = change.skill
    PreviewOpen = true
    sendState()

    SetTimeout(math.max(1000, tonumber(change.autoHideMs) or tonumber(Config.UI.AutoHideMs) or 5000), function()
        if token ~= PreviewToken or MenuOpen then return end
        PreviewOpen = false
        PreviewSkill = nil
        sendState()
    end)
end

RegisterNetEvent('node7-skills:client:sync', function(snapshot, change)
    if type(snapshot) ~= 'table' then return end
    Snapshot = snapshot
    sendSnapshot(change)
    showPreview(change)
end)

RegisterNetEvent('node7-skills:client:registryChanged', function()
    if LoggedIn then requestSync() end
end)

RegisterNetEvent('node7-skills:client:open', openMenu)
RegisterNetEvent('node7-skills:client:close', closeMenu)
RegisterNetEvent('node7-skills:client:toggle', toggleMenu)

RegisterNetEvent('Node7Core:Client:OnPlayerLoaded', function()
    LoggedIn = true
    CreateThread(function()
        Wait(750)
        requestSync()
    end)
end)

RegisterNetEvent('Node7Core:Client:OnPlayerUnload', function()
    LoggedIn = false
    Snapshot = nil
    MenuOpen = false
    PreviewOpen = false
    PreviewSkill = nil
    PreviewToken = PreviewToken + 1
    setFocus(false)
    SendNUIMessage({ action = 'skills:clear' })
end)

RegisterNetEvent('Node7Core:Client:OnJobUpdate', function()
    if LoggedIn then requestSync() end
end)

AddEventHandler('Node7Core:Client:PauseMenuStateChanged', setPaused)
AddEventHandler('node7-core:client:PauseMenuStateChanged', setPaused)

RegisterCommand(Config.Command, function()
    toggleMenu()
end, false)

RegisterCommand(Config.HudCommand, function()
    Preferences.hudEnabled = not Preferences.hudEnabled
    savePreferences()
    sendState()
end, false)

if Config.KeyMapping.Enabled == true then
    if type(RegisterKeyMapping) == 'function' then
        RegisterKeyMapping(Config.Command, 'Open NODE7 skills', 'keyboard', Config.KeyMapping.DefaultKey or 'K')
    else
        debugPrint('RegisterKeyMapping is unavailable. Use /%s.', Config.Command)
    end
end

RegisterNUICallback('ready', function(_, callback)
    sendSnapshot()
    sendState()
    callback({ ok = true })
end)

RegisterNUICallback('close', function(_, callback)
    closeMenu()
    callback({ ok = true })
end)

RegisterNUICallback('refresh', function(_, callback)
    requestSync()
    callback({ ok = true })
end)

RegisterNUICallback('saveSettings', function(data, callback)
    Preferences = validatePreferences(data)
    savePreferences()
    sendState()
    callback({ ok = true, preferences = Preferences })
end)

CreateThread(function()
    loadPreferences()
    Wait(500)

    local playerData = Node7Core.Functions.GetPlayerData()
    LoggedIn = (LocalPlayer and LocalPlayer.state and LocalPlayer.state.isLoggedIn == true)
        or (type(playerData) == 'table' and type(playerData.citizenid) == 'string')

    sendState()
    if LoggedIn then requestSync() end

    while true do
        local pauseState = false
        if GetResourceState('node7-core') == 'started' then
            local ok, result = pcall(function()
                return exports['node7-core']:ShouldHideCoreUI()
            end)
            pauseState = ok and result == true
        end
        setPaused(pauseState)
        Wait(MenuOpen and 100 or 350)
    end
end)

CreateThread(function()
    local controls = Config.Controller and Config.Controller.Controls or {}
    while true do
        if MenuOpen and Config.Controller.Enabled ~= false then
            DisableAllControlActions(tonumber(Config.Controller.Group) or 0)

            local function pressed(control)
                return control and IsDisabledControlJustPressed(tonumber(Config.Controller.Group) or 0, control)
            end

            if pressed(controls.up) then
                SendNUIMessage({ action = 'skills:navigate', direction = 'up' })
            elseif pressed(controls.down) then
                SendNUIMessage({ action = 'skills:navigate', direction = 'down' })
            elseif pressed(controls.left) then
                SendNUIMessage({ action = 'skills:navigate', direction = 'left' })
            elseif pressed(controls.right) then
                SendNUIMessage({ action = 'skills:navigate', direction = 'right' })
            elseif pressed(controls.accept) then
                SendNUIMessage({ action = 'skills:navigate', direction = 'activate' })
            elseif pressed(controls.back) then
                closeMenu()
            end
            Wait(0)
        else
            Wait(250)
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    setFocus(false)
end)

exports('OpenSkills', openMenu)
exports('CloseSkills', closeMenu)
exports('ToggleSkills', toggleMenu)
exports('IsSkillsOpen', function() return MenuOpen end)
exports('IsSkillsHudEnabled', function() return Preferences.hudEnabled end)
exports('SetSkillsHudEnabled', function(state)
    Preferences.hudEnabled = state == true
    savePreferences()
    sendState()
    return Preferences.hudEnabled
end)
exports('GetCachedSkills', function() return Snapshot end)
exports('GetCachedSkill', function(skillName)
    local key = Node7Skills.NormalizeKey(skillName)
    if not key or not Snapshot or type(Snapshot.skills) ~= 'table' then return nil end
    for _, skill in ipairs(Snapshot.skills) do if skill.name == key then return skill end end
    return nil
end)
