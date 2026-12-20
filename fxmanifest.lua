fx_version 'cerulean'
game 'gta5'
lua54 'yes'
use_experimental_fxv2_oal 'yes'

name 'arcane_inventory'
author 'Arcane Survival Framework'
description 'Inventario Standalone + Auto-Bridge Universale (Standalone / ESX / QBCore / Qbox / Arcane): Zaino, Finestre Stash Flottanti, Giberne Munizioni, Portachiavi, Studio Armi 3D, Abiti 3D e Stash SQL'
version '2.1.0'

dependencies {
    'oxmysql',
    'ox_lib'
}

ui_page 'html/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'shared/config.lua',
    'shared/locale.lua',
    'shared/items.lua',
    'shared/weapons_custom.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/database.lua',
    'server/bridge.lua',
    'server/validation.lua',
    'server/equipment.lua',
    'server/inventory.lua',
    'server/drops.lua',
    'server/containers.lua',
    'server/weapons.lua',
    'server/ammunition.lua',
    'server/main.lua',
    'server/search.lua',
    'server/trade.lua',
    'server/commands.lua'
}

client_scripts {
    'client/bridge.lua',
    'client/main.lua',
    'client/equipment.lua',
    'client/preview.lua',
    'client/stashes.lua',
    'client/weapon_studio.lua',
    'client/trade.lua'
}

files {
    'html/index.html',
    'html/style.css',
    'html/themes/*.css',
    'html/assets/survivor.png',
    'html/app.js',
    'html/locale.js',
    'locales/*.json',
    'html/assets/logo.png',
    'html/assets/paperdoll_body.png',
    'html/assets/items/*'
}
