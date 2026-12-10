if not Config.Trunk.Enabled then return end

local Cfg = Config.Trunk
local TABLE = tostring(Cfg.Table or 'utopia_trunks')
assert(TABLE:match('^[%w_]+$'), 'Config.Trunk.Table may only contain letters, numbers and _')

local Trunks = {}        -- [plate] = { items = { [name] = count }, weapons = {...}, cash = n, persist = bool }
local Sessions = {}      -- [src] = { plate, netId, maxWeight }
local OpenBy = {}        -- [plate] = src, one player per trunk prevents duplication
local ModelClass = {}    -- [model] = class, first report wins so it can't be spoofed later
local ModelCapacity = {}

for model, capacity in pairs(Cfg.Vehicles) do
    ModelCapacity[joaat(model)] = tonumber(capacity) or 0
end

local function trim(value)
    return (tostring(value or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function fail(msg, close)
    return { ok = false, msg = msg, close = close or nil }
end

local function plateOf(veh)
    local plate
    if Cfg.PlateStateBag then plate = Entity(veh).state[Cfg.PlateStateBag] end
    return trim(plate or GetVehicleNumberPlateText(veh))
end

---------------------------------------------------------------------------
-- Items, read from the database because ESX.Items is only a snapshot
---------------------------------------------------------------------------

local Items, lastItemRefresh = {}, 0

local function refreshItems()
    local rows = MySQL.query.await('SELECT name, label, weight FROM items')
    if type(rows) ~= 'table' then return end
    local fresh = {}
    for _, row in ipairs(rows) do
        if row.name then
            fresh[row.name] = { label = row.label or row.name, weight = tonumber(row.weight) or 1 }
        end
    end
    Items, lastItemRefresh = fresh, os.time()
end

MySQL.ready(function()
    MySQL.query.await(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `plate`      VARCHAR(12) NOT NULL,
            `items`      LONGTEXT    NOT NULL,
            `weapons`    LONGTEXT    NULL,
            `cash`       BIGINT      NOT NULL DEFAULT 0,
            `updated_at` TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`plate`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;
    ]]):format(TABLE))
    refreshItems()
end)

local function getItem(name)
    if Items[name] then return Items[name] end
    if os.time() - lastItemRefresh >= 10 then
        refreshItems()
        if Items[name] then return Items[name] end
    end
    local esxItem = ESX.Items and ESX.Items[name]
    if esxItem then
        return { label = esxItem.label or name, weight = tonumber(esxItem.weight) or 1 }
    end
end

local function itemInfo(name)
    return getItem(name) or { label = (ESX.GetItemLabel and ESX.GetItemLabel(name)) or name, weight = 1 }
end

local function itemExists(name)
    return getItem(name) ~= nil or (ESX.GetItemLabel ~= nil and ESX.GetItemLabel(name) ~= nil)
end

local function weaponLabel(name)
    local ok, label = pcall(ESX.GetWeaponLabel, name)
    return (ok and label) or name
end

local function validWeaponName(name)
    return type(name) == 'string' and #name <= 64 and name:match('^WEAPON_[%w_]+$') ~= nil
end

-- ESX may store WEAPON_PISTOL or weapon_pistol, returns the stored name and the weapon
local function findPlayerWeapon(xPlayer, name)
    for _, w in ipairs(xPlayer.getLoadout() or {}) do
        if type(w) == 'table' and type(w.name) == 'string' and w.name:upper() == name then
            return w.name, w
        end
    end
end

local function trunkWeight(trunk)
    local total = 0
    for name, count in pairs(trunk.items) do
        total = total + itemInfo(name).weight * count
    end
    return total + #trunk.weapons * (Cfg.WeaponWeight or 0)
end

local function capacityOf(model, class)
    return ModelCapacity[model] or Cfg.Classes[class] or Cfg.DefaultCapacity
end

---------------------------------------------------------------------------
-- Database
---------------------------------------------------------------------------

local function decodeItems(raw)
    local items = {}
    local ok, decoded = pcall(json.decode, raw or '')
    if ok and type(decoded) == 'table' then
        for name, count in pairs(decoded) do
            count = math.floor(tonumber(count) or 0)
            if type(name) == 'string' and count > 0 then items[name] = count end
        end
    end
    return items
end

local function decodeWeapons(raw)
    local weapons = {}
    local ok, decoded = pcall(json.decode, raw or '')
    if ok and type(decoded) == 'table' then
        for _, w in ipairs(decoded) do
            if type(w) == 'table' and validWeaponName(w.name) then
                weapons[#weapons + 1] = {
                    name = w.name,
                    ammo = math.max(0, math.floor(tonumber(w.ammo) or 0)),
                    components = type(w.components) == 'table' and w.components or {},
                    tint = math.floor(tonumber(w.tint) or 0),
                }
            end
        end
    end
    return weapons
end

local function loadTrunk(plate)
    if Trunks[plate] then return Trunks[plate] end

    local persist = true
    if Cfg.SaveOnlyOwned then
        persist = MySQL.scalar.await('SELECT 1 FROM owned_vehicles WHERE plate = ? LIMIT 1', { plate }) ~= nil
    end

    local items, weapons, cash = {}, {}, 0
    if persist then
        local row = MySQL.single.await(('SELECT items, weapons, cash FROM `%s` WHERE plate = ?'):format(TABLE), { plate })
        if row then
            items, weapons = decodeItems(row.items), decodeWeapons(row.weapons)
            cash = math.max(0, math.floor(tonumber(row.cash) or 0))
        end
    end

    -- another request may have loaded it while we were waiting for the database
    Trunks[plate] = Trunks[plate] or { items = items, weapons = weapons, cash = cash, persist = persist }
    return Trunks[plate]
end

local function saveTrunk(plate)
    local trunk = Trunks[plate]
    if not trunk or not trunk.persist then return end

    if next(trunk.items) == nil and #trunk.weapons == 0 and trunk.cash <= 0 then
        MySQL.prepare(('DELETE FROM `%s` WHERE plate = ?'):format(TABLE), { plate })
    else
        MySQL.prepare(
            ('INSERT INTO `%s` (plate, items, weapons, cash) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE items = VALUES(items), weapons = VALUES(weapons), cash = VALUES(cash)'):format(TABLE),
            { plate, json.encode(trunk.items), json.encode(trunk.weapons), trunk.cash }
        )
    end
end

---------------------------------------------------------------------------
-- UI payloads
---------------------------------------------------------------------------

local function playerCash(xPlayer)
    local account = xPlayer.getAccount('money')
    return math.floor(account and tonumber(account.money) or 0)
end

local function cashList(amount)
    if not Cfg.AllowMoney or amount <= 0 then return {} end
    return { { name = 'money', label = _L('cash_label'), count = amount } }
end

local function byLabel(a, b) return tostring(a.label) < tostring(b.label) end

local function playerPayload(xPlayer)
    local items = {}
    for _, item in pairs(xPlayer.getInventory()) do
        if item and item.name and (item.count or 0) > 0 then
            local info = itemInfo(item.name)
            items[#items + 1] = {
                name = item.name,
                label = item.label or info.label,
                count = item.count,
                weight = tonumber(item.weight) or info.weight,
            }
        end
    end
    table.sort(items, byLabel)

    local weapons = {}
    if Cfg.AllowWeapons then
        for _, w in ipairs(xPlayer.getLoadout() or {}) do
            local name = w and type(w.name) == 'string' and w.name:upper()
            if name and name ~= 'WEAPON_UNARMED' and validWeaponName(name) then
                weapons[#weapons + 1] = { name = name, label = weaponLabel(name), ammo = w.ammo or 0 }
            end
        end
        table.sort(weapons, byLabel)
    end

    return {
        items = items, weapons = weapons, accounts = cashList(playerCash(xPlayer)),
        weight = xPlayer.getWeight(), maxWeight = xPlayer.getMaxWeight(),
    }
end

local function trunkPayload(session)
    local trunk = Trunks[session.plate]
    local items = {}
    for name, count in pairs(trunk.items) do
        local info = itemInfo(name)
        items[#items + 1] = { name = name, label = info.label, count = count, weight = info.weight }
    end
    table.sort(items, byLabel)

    local weapons = {}
    for i, w in ipairs(trunk.weapons) do
        weapons[#weapons + 1] = { index = i, name = w.name, label = weaponLabel(w.name), ammo = w.ammo or 0 }
    end

    return {
        items = items, weapons = weapons, accounts = cashList(trunk.cash),
        weaponWeight = Cfg.WeaponWeight or 0, weight = trunkWeight(trunk), maxWeight = session.maxWeight,
    }
end

local function payload(xPlayer, session, msg)
    return { ok = true, msg = msg, player = playerPayload(xPlayer), storage = trunkPayload(session) }
end

---------------------------------------------------------------------------
-- Sessions
---------------------------------------------------------------------------

local function releaseSession(src)
    local session = Sessions[src]
    if session and OpenBy[session.plate] == src then
        OpenBy[session.plate] = nil
    end
    Sessions[src] = nil
end

local function validateSession(src)
    local session = Sessions[src]
    if not session then return nil, _L('no_session') end

    local veh = NetworkGetEntityFromNetworkId(session.netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil, _L('vehicle_gone') end
    if plateOf(veh) ~= session.plate then return nil, _L('plate_changed') end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(veh)) > Cfg.ServerDistance then
        return nil, _L('too_far')
    end
    return session
end

local function validCount(name, count)
    if type(name) ~= 'string' or #name == 0 or #name > 64 then return nil end
    count = math.floor(tonumber(count) or 0)
    return count >= 1 and count or nil
end

---------------------------------------------------------------------------
-- Open
---------------------------------------------------------------------------

ESX.RegisterServerCallback(Event('trunkOpen'), function(src, cb, netId, class)
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return cb(fail()) end

    local veh = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then
        return cb(fail(_L('vehicle_not_found')))
    end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(veh)) > Cfg.ServerDistance then
        return cb(fail(_L('too_far')))
    end

    local plate = plateOf(veh)
    if plate == '' then return cb(fail(_L('no_plate'))) end

    local model = GetEntityModel(veh)
    class = math.floor(tonumber(class) or -1)
    if class < 0 or class > 22 then return cb(fail(_L('invalid_vehicle'))) end
    ModelClass[model] = ModelClass[model] or class
    class = ModelClass[model]

    local capacity = capacityOf(model, class)
    if capacity <= 0 then return cb(fail(_L('no_trunk'))) end

    releaseSession(src)

    local holder = OpenBy[plate]
    if holder and holder ~= src and GetPlayerName(holder) ~= nil then
        return cb(fail(_L('trunk_in_use')))
    end

    OpenBy[plate] = src
    Sessions[src] = { plate = plate, netId = tonumber(netId), maxWeight = capacity }
    loadTrunk(plate)

    local session = Sessions[src]
    if not session then return cb(fail()) end

    local res = payload(xPlayer, session)
    res.plate = plate
    res.owner = xPlayer.getName()
    cb(res)
end)

---------------------------------------------------------------------------
-- Move
---------------------------------------------------------------------------

local function moveWeapon(src, xPlayer, session, dir, name, index)
    if not Cfg.AllowWeapons then return fail(_L('disabled')) end
    name = type(name) == 'string' and name:upper() or ''
    if not validWeaponName(name) then return fail(_L('invalid_weapon')) end

    local trunk = Trunks[session.plate]

    if dir == 'in' then
        if Cfg.WeaponBlacklist[name] then return fail(_L('weapon_blacklisted')) end
        local realName, w = findPlayerWeapon(xPlayer, name)
        if not w then return fail(_L('no_weapon')) end
        if trunkWeight(trunk) + (Cfg.WeaponWeight or 0) > session.maxWeight then return fail(_L('trunk_full')) end

        xPlayer.removeWeapon(realName)
        trunk.weapons[#trunk.weapons + 1] = { name = name, ammo = w.ammo or 0, components = w.components or {}, tint = w.tintIndex or 0 }
    else
        index = math.floor(tonumber(index) or 0)
        local w = trunk.weapons[index]
        if not w or w.name ~= name then return fail(_L('weapon_not_in_trunk')) end
        if findPlayerWeapon(xPlayer, name) then return fail(_L('already_carrying')) end

        table.remove(trunk.weapons, index)
        xPlayer.addWeapon(name, w.ammo or 0)
        for _, comp in ipairs(w.components or {}) do xPlayer.addWeaponComponent(name, comp) end
        if w.tint and w.tint > 0 then xPlayer.setWeaponTint(name, w.tint) end
    end

    saveTrunk(session.plate)
    Log(dir == 'in' and 'trunk_in' or 'trunk_out', src, { plate = session.plate, item = name, label = weaponLabel(name), count = 1 })
    return payload(xPlayer, session)
end

local function moveCash(src, xPlayer, session, dir, name, count)
    if not Cfg.AllowMoney then return fail(_L('disabled')) end
    count = validCount(name, count)
    if not count or name ~= 'money' then return fail(_L('invalid_amount')) end

    local trunk = Trunks[session.plate]
    local have = playerCash(xPlayer)

    if dir == 'in' then
        count = math.min(count, have)
        if count < 1 then return fail(_L('no_cash_on_you')) end
        xPlayer.removeAccountMoney('money', count, 'Trunk ' .. session.plate)
        if playerCash(xPlayer) ~= have - count then return fail(_L('error')) end
        trunk.cash = trunk.cash + count
    else
        count = math.min(count, trunk.cash)
        if count < 1 then return fail(_L('cash_not_in_trunk')) end
        trunk.cash = trunk.cash - count
        xPlayer.addAccountMoney('money', count, 'Trunk ' .. session.plate)
    end

    saveTrunk(session.plate)
    Log(dir == 'in' and 'trunk_in' or 'trunk_out', src, { plate = session.plate, item = 'money', label = _L('cash_label'), count = count })
    return payload(xPlayer, session)
end

local function moveItem(src, xPlayer, session, dir, name, count)
    count = validCount(name, count)
    if not count then return fail(_L('invalid_amount')) end

    local trunk = Trunks[session.plate]
    local weight = itemInfo(name).weight
    local note

    if dir == 'in' then
        if Cfg.Blacklist[name] then return fail(_L('item_blacklisted')) end
        local invItem = xPlayer.getInventoryItem(name)
        if not invItem or (invItem.count or 0) < 1 then return fail(_L('no_item')) end
        count = math.min(count, invItem.count)

        local used = trunkWeight(trunk)
        if used + weight * count > session.maxWeight then
            local fit = weight > 0 and math.floor((session.maxWeight - used) / weight) or count
            if fit < 1 then return fail(_L('trunk_full')) end
            count = math.min(count, fit)
            note = _L('trunk_fits_only', count)
        end

        xPlayer.removeInventoryItem(name, count)
        trunk.items[name] = (trunk.items[name] or 0) + count
    else
        local have = trunk.items[name] or 0
        if have < 1 then return fail(_L('not_in_trunk')) end
        if not itemExists(name) then return fail(_L('unknown_item')) end
        count = math.min(count, have)

        if not xPlayer.canCarryItem(name, count) then
            local free = xPlayer.getMaxWeight() - xPlayer.getWeight()
            local fit = weight > 0 and math.min(count, math.floor(free / weight)) or 0
            while fit > 0 and not xPlayer.canCarryItem(name, fit) do fit = fit - 1 end
            if fit < 1 then return fail(_L('cant_carry')) end
            count = fit
            note = _L('carry_only', count)
        end

        trunk.items[name] = have - count
        if trunk.items[name] <= 0 then trunk.items[name] = nil end
        xPlayer.addInventoryItem(name, count)
    end

    saveTrunk(session.plate)
    Log(dir == 'in' and 'trunk_in' or 'trunk_out', src, { plate = session.plate, item = name, label = itemInfo(name).label, count = count })
    return payload(xPlayer, session, note)
end

ESX.RegisterServerCallback(Event('trunkMove'), function(src, cb, data)
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer or type(data) ~= 'table' or (data.dir ~= 'in' and data.dir ~= 'out') then return cb(fail()) end

    local session, err = validateSession(src)
    if not session then return cb(fail(err, true)) end

    if data.kind == 'weapon' then
        cb(moveWeapon(src, xPlayer, session, data.dir, data.name, data.index))
    elseif data.kind == 'account' then
        cb(moveCash(src, xPlayer, session, data.dir, data.name, data.count))
    else
        cb(moveItem(src, xPlayer, session, data.dir, data.name, data.count))
    end
end)

---------------------------------------------------------------------------
-- Drop (items are removed, nothing is spawned)
---------------------------------------------------------------------------

ESX.RegisterServerCallback(Event('trunkDrop'), function(src, cb, data)
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer or type(data) ~= 'table' or (data.dir ~= 'in' and data.dir ~= 'out') then return cb(fail()) end
    if not Cfg.AllowDrop then return cb(fail(_L('drop_disabled'))) end

    local session, err = validateSession(src)
    if not session then return cb(fail(err, true)) end
    if data.kind == 'account' then return cb(fail(_L('cant_drop_money'))) end

    local trunk = Trunks[session.plate]
    local fromTrunk = data.dir == 'out'

    if data.kind == 'weapon' then
        local name = type(data.name) == 'string' and data.name:upper() or ''
        if not validWeaponName(name) then return cb(fail(_L('invalid_weapon'))) end

        if fromTrunk then
            local index = math.floor(tonumber(data.index) or 0)
            local w = trunk.weapons[index]
            if not w or w.name ~= name then return cb(fail(_L('weapon_not_in_trunk'))) end
            table.remove(trunk.weapons, index)
            saveTrunk(session.plate)
        else
            local realName = findPlayerWeapon(xPlayer, name)
            if not realName then return cb(fail(_L('no_weapon'))) end
            xPlayer.removeWeapon(realName)
        end

        local label = weaponLabel(name)
        Log('trunk_drop', src, { plate = session.plate, item = name, label = label, count = 1 })
        return cb(payload(xPlayer, session, _L('weapon_dropped', label)))
    end

    local name = data.name
    local count = validCount(name, data.count)
    if not count then return cb(fail(_L('invalid_amount'))) end
    if Config.Drop.Blacklist[name] then return cb(fail(_L('cant_drop'))) end

    if fromTrunk then
        local have = trunk.items[name] or 0
        if have < 1 then return cb(fail(_L('not_in_trunk'))) end
        count = math.min(count, have)
        trunk.items[name] = have - count
        if trunk.items[name] <= 0 then trunk.items[name] = nil end
        saveTrunk(session.plate)
    else
        local invItem = xPlayer.getInventoryItem(name)
        if not invItem or (invItem.count or 0) < 1 then return cb(fail(_L('no_item'))) end
        count = math.min(count, invItem.count)
        xPlayer.removeInventoryItem(name, count)
    end

    local label = itemInfo(name).label
    Log('trunk_drop', src, { plate = session.plate, item = name, label = label, count = count })
    cb(payload(xPlayer, session, _L('dropped', count, label)))
end)

RegisterNetEvent(Event('trunkClose'), function()
    releaseSession(source)
end)

AddEventHandler('playerDropped', function()
    releaseSession(source)
end)

---------------------------------------------------------------------------
-- exports.utopia_inventory:GetTrunkInfo(plate, model, class)
-- returns { used = number, max = number } in display units
---------------------------------------------------------------------------

exports('GetTrunkInfo', function(plate, model, class)
    plate = trim(plate)
    if plate == '' then return nil end

    model = math.floor(tonumber(model) or 0)
    if model > 2147483647 then model = model - 4294967296 end

    class = ModelClass[model] or math.floor(tonumber(class) or -1)

    local trunk = loadTrunk(plate)
    return {
        used = trunkWeight(trunk) / WeightDivisor(),
        max  = capacityOf(model, class) / WeightDivisor(),
    }
end)
