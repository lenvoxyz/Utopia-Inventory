local systems = {
    esx = function(msg)
        ESX.ShowNotification(msg)
    end,

    ox_lib = function(msg, kind)
        exports.ox_lib:notify({
            title = Config.Notify.Title,
            description = msg,
            type = kind,
            duration = Config.Notify.Duration,
        })
    end,

    okok = function(msg, kind)
        exports['okokNotify']:Alert(Config.Notify.Title, msg, Config.Notify.Duration, kind)
    end,

    mythic = function(msg, kind)
        exports['mythic_notify']:DoHudText(kind == 'info' and 'inform' or kind, msg, Config.Notify.Duration)
    end,

    custom = function(msg, kind)
        Config.Notify.Custom(msg, kind)
    end,
}

function Notify(msg, kind)
    if type(msg) ~= 'string' or msg == '' then return end
    local send = systems[Config.Notify.System] or systems.esx
    local ok, err = pcall(send, msg, kind or 'info')
    if not ok then
        print(('[%s] notify failed (%s): %s'):format(RESOURCE, Config.Notify.System, err))
    end
end

RegisterNetEvent(Event('notify'), function(msg, kind)
    Notify(msg, kind)
end)
