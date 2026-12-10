Config = {}

--[[
    utopia_inventory
    Everything you can change lives in this file. Server owners should not
    need to touch any other file. Restart the resource after editing.
]]

---------------------------------------------------------------------------
-- General
---------------------------------------------------------------------------

Config.Locale = 'en'            -- 'en' or 'de' (see /locales)
Config.Debug  = false           -- prints extra information to the server console

-- ESX Legacy stores weights in kg -> 1
-- Older servers that still use grams (e.g. max weight 24000) -> 1000
Config.WeightDivisor = 1
Config.WeightUnit    = 'kg'

---------------------------------------------------------------------------
-- Notifications
-- Every message the inventory shows goes through these two functions.
-- type is 'success', 'error' or 'info'.
---------------------------------------------------------------------------

Config.Notify = {
    -- 'esx', 'ox_lib', 'okok', 'mythic', 'custom'
    System = 'esx',

    Duration = 4000,            -- ms (ignored by ESX)
    Title    = 'Inventory',     -- used by systems that support a title

    -- Only used when System = 'custom'. Runs on the client.
    Custom = function(message, type)
        -- TriggerEvent('my_notify', message, type)
    end,
}

---------------------------------------------------------------------------
-- Opening
---------------------------------------------------------------------------

Config.Open = {
    Key     = 'F2',             -- default key, players can change it in Settings > Key Bindings > FiveM
    Command = 'inventory',
    Label   = 'Open inventory',

    CloseWithKey = true,        -- pressing the open key again closes the UI
    CloseOnDeath = true,
    BlockInVehicle = false,     -- disallow opening while sitting in a vehicle
    BlockWhileCuffed = true,    -- uses IsPedCuffed

    -- Extra check before the inventory opens (client side).
    -- Return false to block it, e.g. while a player is in a minigame.
    CanOpen = function()
        return true
    end,
}

---------------------------------------------------------------------------
-- Behaviour
---------------------------------------------------------------------------

Config.CloseOnUse        = true     -- close the UI after using an item
Config.BlockDropInVehicle = true
Config.Blur              = true     -- blur the game behind the UI
Config.BlurFade          = 150      -- ms
Config.SortItems         = 'label'  -- 'label', 'name' or false (keep ESX order)

-- Order in which the player inventory is shown
Config.ShowAccounts = {
    money       = true,             -- cash is shown as an item and can be given
    black_money = false,            -- shown as text in the footer instead
}
Config.ShowWeapons = true

---------------------------------------------------------------------------
-- Giving items to other players
---------------------------------------------------------------------------

Config.Give = {
    Enabled        = true,
    Distance       = 3.0,       -- meters, checked on the server
    MaxTargets     = 6,         -- players listed in the "Nearby" panel
    RefreshMs      = 1000,      -- how often nearby players are refreshed
    ShowServerId   = false,     -- show "[12] Name" instead of "Name"
    AllowMoney     = true,
    AllowWeapons   = true,
    MaxMoneyAmount = 999999999,
}

---------------------------------------------------------------------------
-- Dropping items
-- Dropped items are removed, nothing is spawned on the ground.
---------------------------------------------------------------------------

Config.Drop = {
    Enabled       = true,
    AllowWeapons  = true,
    -- Items that can never be thrown away
    Blacklist = {
        -- ['id_card'] = true,
    },
}

---------------------------------------------------------------------------
-- Security
---------------------------------------------------------------------------

Config.Security = {
    ActionCooldown = 400,       -- ms between two actions of the same player
    MaxActionCount = 1000,      -- max amount per single action
    NearbyCooldown = 250,       -- ms, protects the nearby-players callback
    ClientTimeout  = 8000,      -- ms before the UI unlocks if the server never answers
}

---------------------------------------------------------------------------
-- Logs
-- The Discord webhook is read from a convar so it never reaches the client.
-- Add this to your server.cfg:
--   set utopia_inventory_webhook "https://discord.com/api/webhooks/..."
---------------------------------------------------------------------------

Config.Logs = {
    Enabled  = false,
    Convar   = 'utopia_inventory_webhook',
    Username = 'Inventory Logs',
    Color    = 6707679,         -- decimal color of the Discord embed

    -- Which actions are logged
    Actions = {
        use = false, drop = true, give = true,
        trunk_in = true, trunk_out = true, trunk_drop = true,
    },

    -- Optional: also fire a server event for your own log system
    -- TriggerEvent(Config.Logs.Event, action, source, data)
    Event = nil,
}

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------

Config.UI = {
    Scale   = 0.86,             -- 1.0 = full size at 1080p
    Columns = 5,                -- tiles per row
    MinSlots = 20,              -- empty tiles shown so the grid never looks empty

    ShowFilters   = true,       -- All / Usable / Weapons
    ShowSearch    = true,
    ShowTooltip   = true,
    ShowNearby    = true,       -- right panel with nearby players
    ShowBlackMoney = true,

    NumberFormat = 'en-US',     -- used for amounts, e.g. 'de-DE' -> 1.000

    -- Colors (any CSS color)
    Colors = {
        Primary   = '#8b7bff',  -- gradient start
        Secondary = '#6659df',  -- gradient end
        Accent    = '#8b7bff',  -- selection, focus, highlights
        Danger    = '#ff5c74',
        Money     = '#5cff9d',
        Rare      = '#ffd34b',
        Panel     = 'rgba(13, 12, 17, 0.82)',
        Backdrop  = 'rgba(8, 7, 12, 0.6)',
    },

    -- Items whose name contains one of these words get a golden glow
    RareKeywords = { 'gold', 'diamond', 'ruby', 'sapphire', 'emerald', 'jewel' },

    -- Item images: html/images/<item>.png
    -- Weapons fall back to the official FiveM image if no local file exists
    WeaponImageUrl = 'https://docs.fivem.net/weapons/',
    FallbackImage  = 'box.png',
}

---------------------------------------------------------------------------
-- Trunk
---------------------------------------------------------------------------

Config.Trunk = {
    Enabled = true,
    Key     = 'L',
    Command = 'trunk',
    Label   = 'Open trunk',

    Distance       = 2.0,       -- client: max distance to the trunk
    ServerDistance = 8.0,       -- server: max distance to the vehicle center

    RequireUnlocked = true,
    OpenDoor        = true,     -- open and close the trunk door with the UI
    AllowDrop       = true,     -- show the drop button inside the trunk UI

    -- true  = only vehicles in owned_vehicles are saved to the database
    -- false = every trunk is saved (also NPC cars)
    SaveOnlyOwned = true,
    Table         = 'utopia_trunks',

    -- If your garage script stores the real plate in a state bag, put its key here
    PlateStateBag = nil,

    WeaponWeight = 2.0,
    AllowMoney   = true,
    AllowWeapons = true,

    -- Capacity per vehicle class (0 = no trunk)
    DefaultCapacity = 100,
    Classes = {
        [0]  = 500,   -- Compacts
        [1]  = 450,   -- Sedans
        [2]  = 700,   -- SUVs
        [3]  = 500,   -- Coupes
        [4]  = 400,   -- Muscle
        [5]  = 200,   -- Sports Classics
        [6]  = 400,   -- Sports
        [7]  = 200,   -- Super
        [8]  = 400,   -- Motorcycles
        [9]  = 500,   -- Off-road
        [10] = 600,   -- Industrial
        [11] = 700,   -- Utility
        [12] = 1300,  -- Vans
        [13] = 0,     -- Cycles
        [14] = 1000,  -- Boats
        [15] = 1000,  -- Helicopters
        [16] = 1000,  -- Planes
        [17] = 250,   -- Service
        [18] = 500,   -- Emergency
        [19] = 800,   -- Military
        [20] = 1500,  -- Commercial
        [21] = 0,     -- Trains
        [22] = 0,     -- Open Wheel
    },

    -- Per model, overrides the class value
    Vehicles = {
        ['adder']  = 40,
        ['speedo'] = 650,
        ['mule']   = 1000,
    },

    -- Items and weapons that can not be stored in a trunk
    Blacklist = {
        -- ['phone'] = true,
    },
    WeaponBlacklist = {
        -- ['WEAPON_RPG'] = true,
    },
}

---------------------------------------------------------------------------
-- Icons for custom storages opened through exports.utopia_inventory:OpenStorage
-- (see README). Key = storage id, value = icon name from html/icons.js
---------------------------------------------------------------------------

Config.StorageIcons = {
    trunk = 'car',
}
