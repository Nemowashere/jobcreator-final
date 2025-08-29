-- config.lua
Config = {}

-- Přístup
Config.AdminGroups = { admin = true, superadmin = true }

-- Povolené typy akcí
Config.ActionTypes = {
  harvest = true,      -- sběr surovin
  process = true,      -- zpracování
  sell = true          -- prodej
}

-- Whitelist itemů
Config.ItemWhitelist = {
  grape = true,
  grape_juice = true,
  wine_bottle = true
}

-- Animace/kontrola u akcí
Config.ActionAnimations = {
  harvest = { scenario = 'WORLD_HUMAN_GARDENER_PLANT', time = 3000, freeze = true },
  process = { scenario = 'WORLD_HUMAN_CLIPBOARD', time = 4000, freeze = true },
  sell = { scenario = 'WORLD_HUMAN_CLIPBOARD', time = 2500, freeze = false }
}

-- Limity a ochrany
Config.Security = {
  Enable = true,
  RateLimitWindow = 10,     -- s
  RateLimitMax = 12,        -- eventů/okno
  MaxGrades = 10,
  MaxLabelLength = 48,
  MaxNameLength = 32,
  CoordsBounds = {
    x = { -6000, 6000 },
    y = { -6000, 6000 },
    z = { -200, 2000 }
  }
}

-- Default akce (fallback)
Config.ActionDefaults = {
  harvest = { item = 'grape', count = { min = 1, max = 4 }, cooldown = 3000 },
  process = { from = 'grape', to = 'grape_juice', count = { from = 2, to = 1 }, time = 4000 },
  sell = { item = 'grape_juice', price = 50, cooldown = 3000 }
}

-- Garáž
Config.Garage = { DrawDistance = 20.0 }

-- Inventář
Config.UseAddonInventory = true

-- Whitelist vozidel per job
Config.GarageVehicleWhitelist = {
  police = { 'police', 'police2', 'police3', 'riot' },
  ambulance = { 'ambulance' },
  winery = { 'bison', 'burrito3' }
}

-- Presety NPC modelů (pro nápovědu v NUI)
Config.NPCPresets = {
  's_m_m_dockwork_01',
  's_m_m_gardener_01',
  's_m_m_highsec_01',
  's_f_y_bartender_01',
  'ig_bankman'
}

-- Discord webhooks
Config.Webhooks = {
  Enabled = true,
  URL = 'https://discord.com/api/webhooks/PUT-YOUR-URL-HERE',
  Username = 'JobCreator',
  Avatar = '',
  Colors = {
    Info = 3447003,
    Success = 3066993,
    Warn = 15105570,
    Error = 15158332
  },
  Send = {
    AdminSave = true,
    VehicleSpawn = true,
    Cheaty = true
  }
}