local busy, lastAction, lastNearby = {}, {}, {}

local function round(n)
    return math.floor((tonumber(n) or 0) * 100 + 0.5) / 100
end

local function validItemName(name)
    return type(name) == 'string' and #name > 0 and #name <= 64 and name:match('^[%w_%-%.]+$') ~= nil
end

local function validWeaponName(name)
    return type(name) == 'string' and #name <= 64 and name:upper():match('^WEAPON_[%w_]+$') ~= nil
end

local function validCount(count)
    count = tonumber(count)
    if not count or count ~= count or count == math.huge or count == -math.huge then return nil end
    count = math.floor(count)
    if count < 1 or count > Config.Security.MaxActionCount then return nil end
    return count
end

local function coordsOf(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    local coords = GetEntityCoords(ped)
    if coords.x == 0.0 and coords.y == 0.0 and coords.z == 0.0 then return nil end
    return coords
end

local function inVehicle(src)
    local ped = GetPlayerPed(src)
    return ped and ped ~= 0 and GetVehiclePedIsIn(ped, false) ~= 0
end

local function itemCount(xPlayer, name)
    local item = xPlayer.getInventoryItem(name)
    return item and math.floor(tonumber(item.count) or 0) or 0, item
end

local function usableItems()
    return ESX.GetUsableItems and ESX.GetUsableItems() or {}
end

local function accountMoney(xPlayer, name)
    local account = xPlayer.getAccount(name)
    return account and account.money or 0
end

local function formatMoney(n)
    return (tostring(n):reverse():gsub('(%d%d%d)', '%1.'):reverse():gsub('^%.', ''))
end

local function fail(msg)
    return { ok = false, msg = msg }
end

-- Both players must exist, share a routing bucket and stand close to each other
local function getTarget(src, target)
    target = math.floor(tonumber(target) or 0)
    if target == src then return nil, _L('invalid') end

    local xTarget = ESX.GetPlayerFromId(target)
    if not xTarget or GetPlayerRoutingBucket(src) ~= GetPlayerRoutingBucket(target) then
        return nil, _L('no_target')
    end

    local a, b = coordsOf(src), coordsOf(target)
    if not a or not b or #(a - b) > Config.Give.Distance + 0.5 then
        return nil, _L('no_target')
    end
    return xTarget, nil, target
end

local function buildInventory(xPlayer)
    local divisor = WeightDivisor()
    local usables = usableItems()
    local items = {}

    for _, item in pairs(xPlayer.getInventory() or {}) do
        if type(item) == 'table' and type(item.name) == 'string' then
            local count = math.floor(tonumber(item.count) or 0)
            if count > 0 then
                items[#items + 1] = {
                    name = item.name,
                    label = item.label or item.name,
                    count = count,
                    weight = round((tonumber(item.weight) or 0) / divisor),
                    usable = usables[item.name] == true,
                    canRemove = item.canRemove ~= false,
                    canDrop = Config.Drop.Enabled and not Config.Drop.Blacklist[item.name],
                }
            end
        end
    end

    if Config.SortItems == 'label' then
        table.sort(items, function(a, b) return a.label:lower() < b.label:lower() end)
    elseif Config.SortItems == 'name' then
        table.sort(items, function(a, b) return a.name < b.name end)
    end

    local weapons = {}
    if Config.ShowWeapons then
        for _, w in ipairs((xPlayer.getLoadout and xPlayer.getLoadout()) or xPlayer.loadout or {}) do
            if type(w) == 'table' and type(w.name) == 'string' and w.name ~= 'WEAPON_UNARMED' then
                weapons[#weapons + 1] = {
                    name = w.name,
                    label = w.label or (ESX.GetWeaponLabel and ESX.GetWeaponLabel(w.name)) or w.name,
                    ammo = math.floor(tonumber(w.ammo) or 0),
                }
            end
        end
        table.sort(weapons, function(a, b) return a.label:lower() < b.label:lower() end)
    end

    local accounts = {}
    local cash = math.floor(accountMoney(xPlayer, 'money'))
    if Config.ShowAccounts.money and cash > 0 then
        accounts[#accounts + 1] = { name = 'money', label = _L('cash_label'), count = cash }
    end
    local black = math.floor(accountMoney(xPlayer, 'black_money'))
    if Config.ShowAccounts.black_money and black > 0 then
        accounts[#accounts + 1] = { name = 'black_money', label = 'Black Money', count = black }
    end

    local weight = (xPlayer.getWeight and xPlayer.getWeight()) or xPlayer.weight or 0
    local maxWeight = (xPlayer.getMaxWeight and xPlayer.getMaxWeight()) or xPlayer.maxWeight or 0

    return {
        owner = xPlayer.getName(),
        items = items,
        accounts = accounts,
        weapons = weapons,
        blackMoney = black,
        weight = round(weight / divisor),
        maxWeight = round(maxWeight / divisor),
    }
end

---------------------------------------------------------------------------
-- Actions, everything is validated here
---------------------------------------------------------------------------

local handlers = {}

function handlers.use(src, xPlayer, data)
    local name = data.name
    if not validItemName(name) then return fail(_L('invalid')) end
    if itemCount(xPlayer, name) < 1 then return fail(_L('not_enough')) end
    if not usableItems()[name] then return fail(_L('not_usable')) end

    ESX.UseItem(src, name)
    Log('use', src, { item = name, count = 1 })
    return { ok = true, close = Config.CloseOnUse }
end

function handlers.drop(src, xPlayer, data)
    if not Config.Drop.Enabled then return fail(_L('disabled')) end

    local name, count = data.name, validCount(data.count)
    if not validItemName(name) or not count then return fail(_L('invalid')) end
    if Config.Drop.Blacklist[name] then return fail(_L('cant_drop')) end

    local before, item = itemCount(xPlayer, name)
    if not item or before < count then return fail(_L('not_enough')) end
    if item.canRemove == false then return fail(_L('cant_remove')) end
    if Config.BlockDropInVehicle and inVehicle(src) then return fail(_L('in_vehicle')) end

    local label = item.label or name
    xPlayer.removeInventoryItem(name, count)
    if itemCount(xPlayer, name) ~= before - count then return fail(_L('error')) end

    Log('drop', src, { item = name, label = label, count = count })
    return { ok = true, msg = _L('dropped', count, label) }
end

function handlers.give(src, xPlayer, data)
    if not Config.Give.Enabled then return fail(_L('disabled')) end

    local name, count = data.name, validCount(data.count)
    if not validItemName(name) or not count then return fail(_L('invalid')) end

    local xTarget, err, target = getTarget(src, data.target)
    if not xTarget then return fail(err) end

    local before, item = itemCount(xPlayer, name)
    if not item or before < count then return fail(_L('not_enough')) end
    if item.canRemove == false then return fail(_L('cant_remove')) end
    if xTarget.canCarryItem and not xTarget.canCarryItem(name, count) then return fail(_L('target_full')) end

    local label = item.label or name
    xPlayer.removeInventoryItem(name, count)
    if itemCount(xPlayer, name) ~= before - count then return fail(_L('error')) end
    xTarget.addInventoryItem(name, count)

    Log('give', src, { target = target, item = name, label = label, count = count })
    NotifyPlayer(target, _L('received', count, label, xPlayer.getName()), 'success')
    TriggerClientEvent(Event('refresh'), target)
    return { ok = true, msg = _L('gave', xTarget.getName(), count, label) }
end

function handlers.giveMoney(src, xPlayer, data)
    if not Config.Give.Enabled or not Config.Give.AllowMoney then return fail(_L('disabled')) end

    local amount = tonumber(data.count)
    if not amount or amount ~= amount or amount < 1 or amount > Config.Give.MaxMoneyAmount then
        return fail(_L('invalid'))
    end
    amount = math.floor(amount)

    local xTarget, err, target = getTarget(src, data.target)
    if not xTarget then return fail(err) end

    local account = (data.account == 'black_money' and Config.ShowAccounts.black_money) and 'black_money' or 'money'
    local before = accountMoney(xPlayer, account)
    if before < amount then return fail(_L('no_cash')) end

    xPlayer.removeAccountMoney(account, amount, 'Inventory give')
    if accountMoney(xPlayer, account) ~= before - amount then return fail(_L('error')) end
    xTarget.addAccountMoney(account, amount, 'Inventory give')

    Log('give', src, { target = target, item = account, label = account, count = amount })
    NotifyPlayer(target, _L('cash_received', formatMoney(amount), xPlayer.getName()), 'success')
    TriggerClientEvent(Event('refresh'), target)
    return { ok = true, msg = _L('cash_gave', xTarget.getName(), formatMoney(amount)) }
end

function handlers.dropWeapon(src, xPlayer, data)
    if not Config.Drop.Enabled or not Config.Drop.AllowWeapons then return fail(_L('disabled')) end

    local name = data.name
    if not validWeaponName(name) or not xPlayer.hasWeapon(name) then return fail(_L('not_enough')) end
    if Config.BlockDropInVehicle and inVehicle(src) then return fail(_L('in_vehicle')) end

    local _, weapon = xPlayer.getWeapon(name)
    if not weapon then return fail(_L('not_enough')) end
    local label = weapon.label or name

    xPlayer.removeWeapon(name)
    if xPlayer.hasWeapon(name) then return fail(_L('error')) end

    Log('drop', src, { item = name, label = label, count = 1 })
    return { ok = true, msg = _L('weapon_dropped', label) }
end

function handlers.giveWeapon(src, xPlayer, data)
    if not Config.Give.Enabled or not Config.Give.AllowWeapons then return fail(_L('disabled')) end

    local name = data.name
    if not validWeaponName(name) then return fail(_L('invalid')) end

    local xTarget, err, target = getTarget(src, data.target)
    if not xTarget then return fail(err) end
    if not xPlayer.hasWeapon(name) then return fail(_L('not_enough')) end
    if xTarget.hasWeapon(name) then return fail(_L('target_has_weapon')) end

    local _, weapon = xPlayer.getWeapon(name)
    if not weapon then return fail(_L('not_enough')) end

    local label, ammo, tint = weapon.label or name, weapon.ammo or 0, weapon.tintIndex or 0
    local components = {}
    for i, c in ipairs(weapon.components or {}) do components[i] = c end

    xPlayer.removeWeapon(name)
    if xPlayer.hasWeapon(name) then return fail(_L('error')) end

    xTarget.addWeapon(name, ammo)
    for _, comp in ipairs(components) do
        if comp ~= 'clip_default' and xTarget.addWeaponComponent then
            xTarget.addWeaponComponent(name, comp)
        end
    end
    if tint > 0 and xTarget.setWeaponTint then xTarget.setWeaponTint(name, tint) end

    Log('give', src, { target = target, item = name, label = label, count = 1 })
    NotifyPlayer(target, _L('weapon_received', label, ammo, xPlayer.getName()), 'success')
    TriggerClientEvent(Event('refresh'), target)
    return { ok = true, msg = _L('weapon_gave', label, xTarget.getName()) }
end

---------------------------------------------------------------------------
-- Callbacks
---------------------------------------------------------------------------

ESX.RegisterServerCallback(Event('getInventory'), function(src, cb)
    local xPlayer = ESX.GetPlayerFromId(src)
    cb(xPlayer and buildInventory(xPlayer) or nil)
end)

ESX.RegisterServerCallback(Event('getNearbyPlayers'), function(src, cb)
    local now = GetGameTimer()
    if lastNearby[src] and now - lastNearby[src] < Config.Security.NearbyCooldown then return cb(nil) end
    lastNearby[src] = now

    local coords = coordsOf(src)
    if not coords then return cb({}) end

    local bucket = GetPlayerRoutingBucket(src)
    local found = {}

    for _, xTarget in pairs(ESX.GetExtendedPlayers()) do
        local id = xTarget.source
        if id ~= src and GetPlayerRoutingBucket(id) == bucket then
            local pos = coordsOf(id)
            if pos then
                local dist = #(coords - pos)
                if dist <= Config.Give.Distance then
                    local name = xTarget.getName()
                    if Config.Give.ShowServerId then name = ('[%s] %s'):format(id, name) end
                    found[#found + 1] = { id = id, name = name, dist = dist }
                end
            end
        end
    end

    table.sort(found, function(a, b) return a.dist < b.dist end)

    local result = {}
    for i = 1, math.min(#found, Config.Give.MaxTargets) do
        result[i] = { id = found[i].id, name = found[i].name }
    end
    cb(result)
end)

ESX.RegisterServerCallback(Event('action'), function(src, cb, action, data)
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return cb({ ok = false }) end

    local handler = type(action) == 'string' and handlers[action]
    local now = GetGameTimer()

    if not handler or type(data) ~= 'table' then
        return cb({ ok = false, msg = _L('invalid'), inventory = buildInventory(xPlayer) })
    end
    if busy[src] or (lastAction[src] and now - lastAction[src] < Config.Security.ActionCooldown) then
        return cb({ ok = false, msg = _L('busy'), inventory = buildInventory(xPlayer) })
    end

    busy[src] = true
    lastAction[src] = now

    local ok, result = pcall(handler, src, xPlayer, data)
    busy[src] = nil

    if not ok then
        print(('[%s] action "%s" from %s failed: %s'):format(RESOURCE, action, src, result))
        result = fail(_L('error'))
    elseif type(result) ~= 'table' then
        result = fail(_L('error'))
    end

    local fresh = ESX.GetPlayerFromId(src)
    if fresh then result.inventory = buildInventory(fresh) end
    cb(result)
end)

AddEventHandler('playerDropped', function()
    busy[source], lastAction[source], lastNearby[source] = nil, nil, nil
end)

CreateThread(function()
    if not ESX.GetUsableItems then
        print(('[%s] ESX.GetUsableItems is missing, the "Use" button will never show. Please update ESX Legacy.'):format(RESOURCE))
    end
end)
