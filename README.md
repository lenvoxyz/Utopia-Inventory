<div align="center">

# Utopia Inventory

Drag & drop inventory for FiveM with trunks and a shared storage UI.
Free and open source, made by **Utopia Development**.

![ESX](https://img.shields.io/badge/ESX-Legacy-6659DF?style=flat-square)
![License](https://img.shields.io/badge/License-GPL--3.0-6659DF?style=flat-square)
![Version](https://img.shields.io/badge/Version-1.0.0-6659DF?style=flat-square)

<img src="https://media.discordapp.net/attachments/1516691343072563273/1582036610655060150/Utopia-Inventory-Preview.png?ex=6b2149e8&is=6b1ff868&hm=09cd27ad022e0cc3c3cc25662e783fe32540782de7bf74a590bc577bedd38c3b&quality=lossless" alt="Utopia Inventory Preview" width="900">

</div>

## Features

- Drag & drop between inventory, trunk and any custom storage
- Weight bar for player and storage
- Split stacks with ½, Max or a custom amount
- Search, filters (All / Usable / Weapons) and item tooltips
- Give items, cash and weapons to nearby players
- Right click to move an item instantly
- Vehicle trunks saved per plate, capacity per class or model
- Weapons and cash can be stored in trunks
- Every action is validated on the server
- Notifications for ESX, ox_lib, okokNotify, mythic_notify or your own system
- Optional Discord logs
- English and German included, colors and layout fully configurable

## Requirements

- [es_extended](https://github.com/esx-framework/esx_core) (ESX Legacy)
- [oxmysql](https://github.com/overextended/oxmysql)

## Installation

1. Download the latest release and put the folder into your `resources` directory.
2. Make sure the folder is named `utopia_inventory`.
3. Add it to your `server.cfg` after ESX and oxmysql:

```cfg
ensure oxmysql
ensure es_extended
ensure utopia_inventory
```

4. Go through `config.lua` and restart the server.

The trunk table is created automatically on the first start.

## Configuration

Everything is in `config.lua`. The most important sections:

| Section | What it does |
|---|---|
| `Config.Notify` | Pick your notification system or write your own function |
| `Config.Open` | Key, command and when the inventory may open |
| `Config.Give` | Giving items, cash and weapons, distance and limits |
| `Config.Drop` | Throwing items away, blacklist |
| `Config.Security` | Cooldowns and limits against spam |
| `Config.Logs` | Discord webhook and log events |
| `Config.UI` | Colors, scale, columns, which panels are shown |
| `Config.Trunk` | Trunk key, capacity per class and model, blacklists |

### Notifications

```lua
Config.Notify = {
    System = 'custom',
    Custom = function(message, type)
        TriggerEvent('my_notify', message, type) -- type: success, error, info
    end,
}
```

### Discord logs

The webhook is read from a convar so it never reaches the client:

```cfg
set utopia_inventory_webhook "https://discord.com/api/webhooks/..."
```

Then set `Config.Logs.Enabled = true`.

## Item images

Put a PNG named like the item into `html/images/`, for example `water.png` for the item `water`.
Weapons use `weapon_pistol.png` or fall back to the official FiveM weapon image.
Missing images show `box.png`.

## Exports

### Client

```lua
exports.utopia_inventory:OpenInventory()
exports.utopia_inventory:CloseInventory()
exports.utopia_inventory:IsOpen()
```

### Custom storages

Any resource can use the storage UI, for example for stashes or lockers.
All checks happen in your own server callback.

```lua
exports.utopia_inventory:OpenStorage({
    id       = 'my_stash',
    title    = 'Stash',
    subtitle = 'Eclipse Towers',
    icon     = 'home',
    move     = 'my_resource:move',  -- ESX server callback
    drop     = nil,                 -- optional
    data     = { player = playerData, storage = storageData },
})

exports.utopia_inventory:UpdateStorage('my_stash', { player = ..., storage = ... })
exports.utopia_inventory:CloseStorage('my_stash')
```

`player` and `storage` look like this:

```lua
{ items = {}, weapons = {}, accounts = {}, weight = 0, maxWeight = 100 }
```

Your callback receives `{ dir = 'in' | 'out', kind = 'item' | 'weapon' | 'account', name, count, index }`
and returns `{ player = ..., storage = ..., msg = 'optional', close = false }`.
`in` means from the player into the storage.

### Server

```lua
-- used and max trunk weight, e.g. for a garage menu
local info = exports.utopia_inventory:GetTrunkInfo(plate, model, class)
print(info.used, info.max)
```

## Credits

- Fonts: Rajdhani (SIL Open Font License)
- Icons: Material Design Icons (Apache-2.0)

## License

Released under the [GPL-3.0](LICENSE). You can use, change and share it for free.
If you publish a modified version, it has to stay open source under the same license.

---

<div align="center">

**Utopia Development** · Scripts. Systems. Quality.

</div>
