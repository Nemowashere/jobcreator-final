-- fxmanifest.lua
fx_version 'cerulean'
game 'gta5'

name 'jobcreator'
author 'Hans'
description 'JobCreator'
version '1.1.0'

ui_page 'html/index.html'

files {
  'html/index.html',
  'html/style.css',
  'html/app.js'
}

shared_script 'config.lua'
client_script 'client/main.lua'
server_scripts {
  '@oxmysql/lib/MySQL.lua',
  'server/main.lua'
}

dependencies {
  'oxmysql',
  'es_extended',
  'ox_target',
  'okokNotify'
}

lua54 'yes'
