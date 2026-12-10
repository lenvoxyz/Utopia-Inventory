local webhook = GetConvar(Config.Logs.Convar or '', '')

function NotifyPlayer(src, msg, kind)
    if msg then
        TriggerClientEvent(Event('notify'), src, msg, kind or 'info')
    end
end

local function playerLine(src)
    local identifier = '-'
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        if id:sub(1, 8) == 'license:' then identifier = id break end
    end
    return ('%s (ID %s)\n`%s`'):format(GetPlayerName(src) or '?', src, identifier)
end

-- action: string, src: player, data: table with simple values
function Log(action, src, data)
    if not Config.Logs.Enabled or not Config.Logs.Actions[action] then return end
    data = data or {}

    if Config.Logs.Event then
        TriggerEvent(Config.Logs.Event, action, src, data)
    end

    if webhook == '' then return end

    local fields = { { name = 'Player', value = playerLine(src), inline = true } }
    if data.target then
        fields[#fields + 1] = { name = 'Target', value = playerLine(data.target), inline = true }
    end
    if data.item then
        fields[#fields + 1] = { name = 'Item', value = ('%sx %s (`%s`)'):format(data.count or 1, data.label or data.item, data.item), inline = false }
    end
    if data.plate then
        fields[#fields + 1] = { name = 'Plate', value = data.plate, inline = true }
    end

    PerformHttpRequest(webhook, function() end, 'POST', json.encode({
        username = Config.Logs.Username,
        embeds = { {
            title = action:gsub('_', ' '):upper(),
            color = Config.Logs.Color,
            fields = fields,
            timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
        } },
    }), { ['Content-Type'] = 'application/json' })
end
