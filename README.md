<div align="center">

# Utopia Inventory

**A modern drag & drop inventory for FiveM – clean, fast and built for roleplay.**

![FiveM](https://img.shields.io/badge/FiveM-Resource-F40552?style=for-the-badge)
![ESX](https://img.shields.io/badge/ESX-Legacy-1f6feb?style=for-the-badge)
![Status](https://img.shields.io/badge/Status-Active-2ea043?style=for-the-badge)
![Made by](https://img.shields.io/badge/Made%20by-Utopia%20Development-6659DF?style=for-the-badge)

<img src="https://media.discordapp.net/attachments/1524378961247993997/1579668398038847540/5b64cc45-e2f5-40ff-bc2c-6af9cbd23072.png?ex=6b1aa696&is=6b195516&hm=409ad73abec5accaed2daee21ddb1b5fe9ea09fdbf4ccdc6bb33e14e21ffff61&quality=lossless" alt="Utopia Inventory Preview" width="900">

</div>

---

## ✨ Features

| | |
|---|---|
| 🎒 **Drag & Drop** | Move items freely between your inventory, trunks and stashes |
| ⚖️ **Weight System** | Live weight bars for player and secondary inventories |
| ✂️ **Stack Splitting** | Move half, max or a custom amount with one click |
| 🔍 **Search** | Instantly filter items by name |
| 🖱️ **Quick Move** | Right-click moves an item instantly |
| 💬 **Tooltips** | Hover any item to see its total weight and weight per item |
| 🚗 **Trunk & Stash** | Vehicle trunks with plate display and custom stashes |
| 🗑️ **Drop Zone** | Drop or delete items directly from the UI |
| 🎨 **Clean UI** | Minimal dark design with colored rarity bars |

---

## 📦 Requirements

- [es_extended](https://github.com/esx-framework/esx_core) (ESX Legacy)
- [oxmysql](https://github.com/overextended/oxmysql)

---

## ⚙️ Installation

1. Download the latest release and drop the folder into your `resources` directory.
2. Rename the folder to `utopia_inventory` (if needed).
3. Add this to your `server.cfg` **after** ESX and oxmysql:

```cfg
ensure oxmysql
ensure es_extended
ensure utopia_inventory
```

4. Adjust everything you need in `config.lua`.
5. Restart your server – done.

---

## 🎮 Usage

| Action | How |
|---|---|
| Open inventory | `TAB` (default) |
| Move item | Drag & drop |
| Quick move | Right-click |
| Split stack | Set an amount or use `½` / `Max` |
| Whole stack | Leave the amount empty |

---

## 🛠️ Configuration

All settings – keybinds, max weights, slot counts and item definitions – are located in `config.lua` and are commented for easy editing.

---

## 💬 Support

Found a bug or need help? Join our Discord and open a ticket.

[![Discord](https://img.shields.io/badge/Discord-Utopia%20Development-5865F2?style=for-the-badge&logo=discord&logoColor=white)](https://discord.gg/utopiaxyz)

---

<div align="center">

**Utopia Development** · Scripts. Systems. Quality.

</div>
