ESX = exports['es_extended']:getSharedObject()

RESOURCE = GetCurrentResourceName()

function Event(name)
    return RESOURCE .. ':' .. name
end

function _L(key, ...)
    local lang = Locales[Config.Locale] or Locales['en']
    local text = lang[key] or Locales['en'][key] or key
    if select('#', ...) > 0 then
        return text:format(...)
    end
    return text
end

function WeightDivisor()
    local d = tonumber(Config.WeightDivisor) or 1
    return d > 0 and d or 1
end

function DebugPrint(...)
    if Config.Debug then
        print(('[%s]'):format(RESOURCE), ...)
    end
end
