fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'utopia_inventory'
author 'Utopia Development'
description 'Drag & drop inventory with trunk and storage support for ESX Legacy'
version '1.0.0'
license 'GPL-3.0'
repository 'https://github.com/lenvoxyz/Utopia-Inventory'

shared_scripts {
    'config.lua',
    'locales/*.lua',
    'shared/main.lua',
}

client_scripts {
    'client/notify.lua',
    'client/main.lua',
    'client/storage.lua',
    'client/trunk.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/logs.lua',
    'server/main.lua',
    'server/trunk.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/icons.js',
    'html/script.js',
    'html/fonts/*.woff2',
    'html/images/*.png',
}

dependencies {
    'es_extended',
    'oxmysql',
}
