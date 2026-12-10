local isOpen = false
local isOpening = false
local session = 0
local actionPending = false
local actionToken = 0
local refreshQueued = false
local lastNearbyJson = nil
local uiReady = false

-- The NUI gets its settings and texts once, before the first open
function SetupUI()
    if uiReady then return end
    uiReady = true
    local lang = Locales[Config.Locale] or Locales['en']
    SendNUIMessage({
        action = 'setup',
        ui = Config.UI,
        lang = lang.ui,
        openKey = Config.Open.CloseWithKey and Config.Open.Key or nil,
        unit = Config.WeightUnit,
        giveEnabled = Config.Give.Enabled,
        icons = Config.StorageIcons,
    })
end

local function isDead()
    local ped = PlayerPedId()
    return IsEntityDead(ped) or IsPedDeadOrDying(ped, true)
end

local function canOpen()
    if not ESX.IsPlayerLoaded() or IsPauseMenuActive() or isDead() then return false end
    if Storage and Storage.isOpen() then return false end

    local ped = PlayerPedId()
    if Config.Open.BlockInVehicle and IsPedInAnyVehicle(ped, false) then return false end
    if Config.Open.BlockWhileCuffed and IsPedCuffed(ped) then return false end

    local ok, allowed = pcall(Config.Open.CanOpen)
    return not ok or allowed ~= false
end

-- Blur fades are queued so switching between inventory and trunk never leaves it stuck
local blurWanted, blurActive, blurRunning = false, false, false

function SetBlur(on)
    if not Config.Blur then return end
    blurWanted = on
    if blurRunning then return end
    blurRunning = true
    CreateThread(function()
        Wait(0)
        while blurActive ~= blurWanted do
            blurActive = blurWanted
            if blurActive then
                TriggerScreenblurFadeIn(Config.BlurFade + 0.0)
            else
                TriggerScreenblurFadeOut(Config.BlurFade + 0.0)
            end
            Wait(Config.BlurFade + 50)
        end
        blurRunning = false
    end)
end

local function closeInventory()
    if not isOpen and not isOpening then return end
    isOpen = false
    isOpening = false
    actionPending = false
    lastNearbyJson = nil
    session = session + 1
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    SetBlur(false)
end

Inventory = { close = closeInventory }

local function startWatchers(mySession)
    if Config.Give.Enabled then
        CreateThread(function()
            while isOpen and session == mySession do
                ESX.TriggerServerCallback(Event('getNearbyPlayers'), function(players)
                    if not isOpen or session ~= mySession or type(players) ~= 'table' then return end
                    local encoded = json.encode(players)
                    if encoded ~= lastNearbyJson then
                        lastNearbyJson = encoded
                        SendNUIMessage({ action = 'nearby', players = players })
                    end
                end)
                Wait(Config.Give.RefreshMs)
            end
        end)
    end

    if Config.Open.CloseOnDeath then
        CreateThread(function()
            while isOpen and session == mySession do
                if isDead() then
                    closeInventory()
                    break
                end
                Wait(250)
            end
        end)
    end
end

local function openInventory()
    if isOpen or isOpening or not canOpen() then return end

    isOpening = true
    session = session + 1
    local mySession = session

    ESX.TriggerServerCallback(Event('getInventory'), function(inventory)
        if not isOpening or session ~= mySession then return end
        isOpening = false
        if type(inventory) ~= 'table' or not canOpen() then return end

        SetupUI()
        isOpen = true
        lastNearbyJson = nil
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', inventory = inventory, owner = inventory.owner })
        SetBlur(true)
        startWatchers(mySession)
    end)
end

local function requestRefresh()
    if not isOpen or refreshQueued then return end
    refreshQueued = true

    SetTimeout(150, function()
        refreshQueued = false
        if not isOpen then return end
        local mySession = session
        ESX.TriggerServerCallback(Event('getInventory'), function(inventory)
            if isOpen and session == mySession and type(inventory) == 'table' then
                SendNUIMessage({ action = 'update', inventory = inventory })
            end
        end)
    end)
end

local function finishNui(ok)
    SendNUIMessage({ action = 'actionDone', ok = ok == true })
end

local function runAction(action, payload)
    if not isOpen or actionPending then
        return finishNui(false)
    end

    actionPending = true
    actionToken = actionToken + 1
    local myToken = actionToken

    SetTimeout(Config.Security.ClientTimeout, function()
        if actionPending and actionToken == myToken then
            actionPending = false
            finishNui(false)
        end
    end)

    ESX.TriggerServerCallback(Event('action'), function(result)
        if actionToken ~= myToken then return end
        actionPending = false

        result = type(result) == 'table' and result or {}
        Notify(result.msg, result.ok and 'success' or 'error')

        if not isOpen then return end
        if type(result.inventory) == 'table' then
            SendNUIMessage({ action = 'update', inventory = result.inventory })
        end
        finishNui(result.ok)

        if result.ok and result.close then
            closeInventory()
        end
    end, action, payload)
end

RegisterCommand(Config.Open.Command, function()
    if isOpen then closeInventory() else openInventory() end
end, false)

RegisterKeyMapping(Config.Open.Command, Config.Open.Label, 'keyboard', Config.Open.Key)

---------------------------------------------------------------------------
-- NUI callbacks
---------------------------------------------------------------------------

local function isString(v) return type(v) == 'string' end
local function isNumber(v) return tonumber(v) ~= nil end

-- name -> { server action, required fields }
local nuiActions = {
    useItem    = { 'use',        { name = isString } },
    dropItem   = { 'drop',       { name = isString, count = isNumber } },
    giveItem   = { 'give',       { name = isString, count = isNumber, target = isNumber } },
    giveMoney  = { 'giveMoney',  { count = isNumber, target = isNumber } },
    dropWeapon = { 'dropWeapon', { name = isString } },
    giveWeapon = { 'giveWeapon', { name = isString, target = isNumber } },
}

for callback, def in pairs(nuiActions) do
    RegisterNUICallback(callback, function(data, cb)
        cb({ ok = true })
        if type(data) ~= 'table' then return finishNui(false) end

        local payload = {}
        for field, check in pairs(def[2]) do
            if not check(data[field]) then return finishNui(false) end
            payload[field] = data[field]
        end
        if type(data.account) == 'string' then payload.account = data.account end
        runAction(def[1], payload)
    end)
end

RegisterNUICallback('close', function(_, cb)
    closeInventory()
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Keep the UI in sync
---------------------------------------------------------------------------

RegisterNetEvent('esx:addInventoryItem', requestRefresh)
RegisterNetEvent('esx:removeInventoryItem', requestRefresh)
RegisterNetEvent('esx:setAccountMoney', requestRefresh)
RegisterNetEvent(Event('refresh'), requestRefresh)

AddEventHandler('esx:onPlayerDeath', function()
    if Config.Open.CloseOnDeath then closeInventory() end
end)

RegisterNetEvent('esx:onPlayerLogout', closeInventory)

AddEventHandler('onResourceStop', function(name)
    if name ~= RESOURCE then return end
    SetNuiFocus(false, false)
    if blurActive or blurWanted then TriggerScreenblurFadeOut(0.0) end
end)

exports('OpenInventory', openInventory)
exports('CloseInventory', closeInventory)
exports('IsOpen', function() return isOpen end)
