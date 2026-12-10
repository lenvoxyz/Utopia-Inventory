--[[
    Shared storage UI used by the trunk and by other resources.

    exports.utopia_inventory:OpenStorage({
        id       = 'my_stash',            -- unique id
        title    = 'Stash',
        subtitle = 'Eclipse Towers',
        icon     = 'home',                -- optional, see html/icons.js
        move     = 'my_resource:move',    -- ESX server callback for moving items
        drop     = nil,                   -- ESX server callback for dropping (nil = no button)
        data     = { player = {...}, storage = {...} },
    })

    player / storage = { items, weapons, accounts, weight, maxWeight, weaponWeight }

    The move/drop callback receives
        { dir = 'in' | 'out', kind = 'item' | 'weapon' | 'account', name, count, index }
    (in = from the player, out = from the storage) and has to answer with
        { player = {...}, storage = {...}, msg = string?, close = bool? }

    All checks have to happen in that callback on the server.

    Other exports: UpdateStorage(id, data), CloseStorage(id)
    When the UI closes this local event fires: '<resource>:storageClosed' (id)
]]

local current = nil

Storage = {}

function Storage.isOpen()
    return current ~= nil
end

function Storage.close(id)
    if not current or (id and current.id ~= id) then return end
    local closed = current.id
    current = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'storageClose' })
    SetBlur(false)
    TriggerEvent(Event('storageClosed'), closed)
end

function Storage.open(opts, owner)
    if type(opts) ~= 'table' or type(opts.id) ~= 'string' or type(opts.move) ~= 'string' or type(opts.data) ~= 'table' then
        return false
    end

    if current and current.id ~= opts.id then Storage.close() end
    Inventory.close()
    SetupUI()

    current = { id = opts.id, owner = owner, move = opts.move, drop = opts.drop }
    SetNuiFocus(true, true)
    SendNUIMessage({
        action    = 'storageOpen',
        id        = opts.id,
        icon      = opts.icon,
        owner     = opts.data.owner,
        title     = opts.title,
        subtitle  = opts.subtitle,
        allowDrop = opts.drop ~= nil,
        divider   = WeightDivisor(),
        player    = opts.data.player,
        storage   = opts.data.storage,
    })
    SetBlur(true)
    return true
end

function Storage.update(id, data)
    if not current or current.id ~= id or type(data) ~= 'table' then return end
    SendNUIMessage({ action = 'storageUpdate', player = data.player, storage = data.storage })
end

exports('OpenStorage', function(opts) return Storage.open(opts, GetInvokingResource()) end)
exports('UpdateStorage', function(id, data) Storage.update(id, data) end)
exports('CloseStorage', function(id) Storage.close(id) end)

local function forward(field)
    return function(data, cb)
        local active = current
        if not active or not active[field] or type(data) ~= 'table' then
            return cb({ ok = false })
        end

        ESX.TriggerServerCallback(active[field], function(res)
            if type(res) ~= 'table' then res = { ok = false } end
            if res.msg then Notify(res.msg, res.ok == false and 'error' or 'info') end
            cb(res)
            if res.close and current == active then Storage.close() end
        end, data)
    end
end

RegisterNUICallback('storageMove', forward('move'))
RegisterNUICallback('storageDrop', forward('drop'))

RegisterNUICallback('storageClose', function(_, cb)
    Storage.close()
    cb({ ok = true })
end)

AddEventHandler('esx:onPlayerDeath', function() Storage.close() end)
RegisterNetEvent('esx:onPlayerLogout', function() Storage.close() end)

AddEventHandler('onResourceStop', function(res)
    if current and (res == RESOURCE or res == current.owner) then
        Storage.close()
    end
end)
