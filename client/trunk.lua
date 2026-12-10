if not Config.Trunk.Enabled then return end

local Cfg = Config.Trunk
local STORAGE_ID = 'trunk'
local TRUNK_DOOR = 5

local isOpen, isOpening = false, false
local currentVeh = nil

local function trunkCoords(veh)
    local bone = GetEntityBoneIndexByName(veh, 'boot')
    if bone ~= -1 then
        return GetWorldPositionOfEntityBone(veh, bone)
    end
    local min = GetModelDimensions(GetEntityModel(veh))
    return GetOffsetFromEntityInWorldCoords(veh, 0.0, min.y - 0.3, 0.0)
end

local function isLocked(veh)
    return GetVehicleDoorLockStatus(veh) >= 2
end

local function closestTrunk()
    local pos = GetEntityCoords(PlayerPedId())
    local best, bestDist = nil, Cfg.Distance

    for _, veh in ipairs(GetGamePool('CVehicle')) do
        if #(pos - GetEntityCoords(veh)) < 12.0 then
            local dist = #(pos - trunkCoords(veh))
            if dist <= bestDist then
                best, bestDist = veh, dist
            end
        end
    end
    return best
end

AddEventHandler(Event('storageClosed'), function(id)
    if id ~= STORAGE_ID or not isOpen then return end
    isOpen = false
    if Cfg.OpenDoor and currentVeh and DoesEntityExist(currentVeh) then
        SetVehicleDoorShut(currentVeh, TRUNK_DOOR, false)
    end
    currentVeh = nil
    TriggerServerEvent(Event('trunkClose'))
end)

local function watch()
    CreateThread(function()
        while isOpen do
            Wait(500)
            if not isOpen then break end

            local ped = PlayerPedId()
            local gone = not currentVeh or not DoesEntityExist(currentVeh)
            local tooFar = gone or #(GetEntityCoords(ped) - trunkCoords(currentVeh)) > Cfg.Distance + 1.5
            local locked = not gone and Cfg.RequireUnlocked and isLocked(currentVeh)

            if tooFar or locked or IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) then
                Storage.close(STORAGE_ID)
                break
            end
        end
    end)
end

local function openTrunk()
    if isOpen or isOpening or Storage.isOpen() then return end

    local ped = PlayerPedId()
    if IsEntityDead(ped) then return end
    if IsPedInAnyVehicle(ped, false) then return Notify(_L('leave_vehicle'), 'error') end

    local veh = closestTrunk()
    if not veh then return Notify(_L('no_trunk_nearby'), 'error') end
    if Cfg.RequireUnlocked and isLocked(veh) then return Notify(_L('vehicle_locked'), 'error') end

    if not NetworkGetEntityIsNetworked(veh) then
        NetworkRegisterEntityAsNetworked(veh)
    end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    if not netId or netId == 0 then return Notify(_L('trunk_failed'), 'error') end

    isOpening = true

    ESX.TriggerServerCallback(Event('trunkOpen'), function(res)
        isOpening = false

        if not res or not res.ok then
            if res and res.msg then Notify(res.msg, 'error') end
            return
        end

        if not DoesEntityExist(veh) or IsEntityDead(PlayerPedId()) or Storage.isOpen() then
            TriggerServerEvent(Event('trunkClose'))
            return
        end

        isOpen = true
        currentVeh = veh
        if Cfg.OpenDoor then
            SetVehicleDoorOpen(veh, TRUNK_DOOR, false, false)
        end

        Storage.open({
            id       = STORAGE_ID,
            icon     = 'car',
            title    = _L('trunk_title'),
            subtitle = res.plate,
            move     = Event('trunkMove'),
            drop     = Cfg.AllowDrop and Event('trunkDrop') or nil,
            data     = res,
        })

        watch()
    end, netId, GetVehicleClass(veh))
end

RegisterCommand(Cfg.Command, openTrunk, false)
RegisterKeyMapping(Cfg.Command, Cfg.Label, 'keyboard', Cfg.Key)
