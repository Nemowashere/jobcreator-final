-- server/main.lua
local ESX = exports['es_extended']:getSharedObject()
local ACL = {}
local Tokens = {}

-- Utils
local function isAdmin(xPlayer)
  if not xPlayer then return false end
  local g = (xPlayer.getGroup and xPlayer.getGroup()) or 'user'
  return Config.AdminGroups[g] == true
end

local function rlKey(src) return ('%s:%s'):format(src, math.floor(os.time() / Config.Security.RateLimitWindow)) end
local function rateLimit(src)
  if not Config.Security.Enable then return false end
  local key = rlKey(src)
  ACL[key] = (ACL[key] or 0) + 1
  return ACL[key] > Config.Security.RateLimitMax
end

local function sanitizeJobName(s) s = tostring(s or ''):gsub('%W', '_'); return s:sub(1, Config.Security.MaxNameLength) end
local function sanitizeLabel(s) s = tostring(s or ''):gsub('[\r\n]', ' '); return s:sub(1, Config.Security.MaxLabelLength) end
local function withinBounds(v)
  local ok = v and v.x and v.y and v.z; if not ok then return false end
  local b = Config.Security.CoordsBounds
  return (v.x >= b.x[1] and v.x <= b.x[2]) and (v.y >= b.y[1] and v.y <= b.y[2]) and (v.z >= b.z[1] and v.z <= b.z[2])
end
local function genToken() return ('%d%x'):format(os.time(), math.random(111111, 999999)) end

-- Webhook
local function sendWebhook(title, description, color, fields)
  if not (Config.Webhooks.Enabled and Config.Webhooks.URL and Config.Webhooks.URL ~= '') then return end
  local embeds = {{
    title = title,
    description = description,
    color = color or Config.Webhooks.Colors.Info,
    timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    fields = fields or {}
  }}
  local payload = {
    username = Config.Webhooks.Username or 'JobCreator',
    avatar_url = Config.Webhooks.Avatar or nil,
    embeds = embeds
  }
  PerformHttpRequest(Config.Webhooks.URL, function() end, 'POST', json.encode(payload), { ['Content-Type'] = 'application/json' })
end

-- /jobcreate
RegisterCommand('jobcreate', function(source)
  local xPlayer = ESX.GetPlayerFromId(source)
  if not xPlayer or not isAdmin(xPlayer) then
    TriggerClientEvent('okokNotify:Alert', source, 'Job Creator', 'Nemáš oprávnění.', 5000, 'error')
    return
  end
  if rateLimit(source) then return end
  Tokens[source] = genToken()
  TriggerClientEvent('jobcreator:openUI', source, Tokens[source])
end, false)

-- NUI helper: resources pro job (pro NPC rozbalovačky)
ESX.RegisterServerCallback('jobcreator:getJobResources', function(src, cb, jobName)
  local data = { storages = {}, garages = {}, actions = {}, vehicles = {} }
  if not jobName or jobName == '' then cb(data) return end
  local s = MySQL.query.await('SELECT id FROM job_storages WHERE job_name = ?', { jobName }) or {}
  for _, r in ipairs(s) do data.storages[#data.storages+1] = { id = r.id, label = ('Sklad #%d'):format(r.id) } end
  local g = MySQL.query.await('SELECT id FROM job_garages WHERE job_name = ?', { jobName }) or {}
  for _, r in ipairs(g) do data.garages[#data.garages+1] = { id = r.id, label = ('Garáž #%d'):format(r.id) } end
  local a = MySQL.query.await('SELECT id, action_type FROM job_actions WHERE job_name = ?', { jobName }) or {}
  for _, r in ipairs(a) do data.actions[#data.actions+1] = { id = r.id, label = ('%s #%d'):format(r.action_type, r.id) } end
  data.vehicles = Config.GarageVehicleWhitelist[jobName] or {}
  cb(data)
end)

-- Uložení jobu
RegisterNetEvent('jobcreator:saveAll', function(payload, token)
  local src = source
  if rateLimit(src) then
    if Config.Webhooks.Send.Cheaty then sendWebhook('Rate limit', ('Player %s překročil rate limit při saveAll'):format(src), Config.Webhooks.Colors.Warn) end
    return
  end
  local xPlayer = ESX.GetPlayerFromId(src)
  if not xPlayer or not isAdmin(xPlayer) or token ~= Tokens[src] then return end

  if type(payload) ~= 'table' then return end
  payload.name = sanitizeJobName(payload.name)
  payload.label = sanitizeLabel(payload.label)
  if payload.name == '' or payload.label == '' then
    TriggerClientEvent('okokNotify:Alert', src, 'Job Creator', 'Neplatný název nebo label.', 6000, 'error')
    return
  end

  local grades = payload.grades or {}
  if #grades == 0 or #grades > Config.Security.MaxGrades then
    TriggerClientEvent('okokNotify:Alert', src, 'Job Creator', 'Počet grades je neplatný.', 6000, 'error')
    return
  end
  for _, g in ipairs(grades) do
    g.label = sanitizeLabel(g.label)
    g.grade = tonumber(g.grade) or 0
    g.salary = tonumber(g.salary) or 0
    if g.label == '' or g.grade < 0 or g.grade > 20 or g.salary < 0 or g.salary > 100000 then
      TriggerClientEvent('okokNotify:Alert', src, 'Job Creator', 'Neplatný záznam grade.', 6000, 'error')
      return
    end
  end

  local function checkCoordsList(list, what)
    for _, v in ipairs(list or {}) do
      local c = v.coords or v
      if not withinBounds(c) then
        TriggerClientEvent('okokNotify:Alert', src, 'Job Creator', what .. ' mimo hranice mapy.', 6000, 'error')
        return false
      end
    end
    return true
  end
  if not checkCoordsList(payload.garages or {}, 'Garáž') then return end
  if not checkCoordsList(payload.storages or {}, 'Sklad') then return end
  if not checkCoordsList(payload.personalStorages or {}, 'Osobní sklad') then return end

  local actions = payload.actions or {}
  for _, ac in ipairs(actions) do
    if not withinBounds(ac.coords) or not Config.ActionTypes[ac.action_type] then
      TriggerClientEvent('okokNotify:Alert', src, 'Job Creator', 'Neplatná akce.', 6000, 'error')
      return
    end
    ac.settings = ac.settings or {}
    if ac.action_type == 'harvest' then
      local item = tostring(ac.settings.item or 'grape')
      if not Config.ItemWhitelist[item] then
        TriggerClientEvent('okokNotify:Alert', src, 'Job Creator', 'Nepovolený item pro harvest.', 6000, 'error')
        return
      end
      ac.settings.item = item
      ac.settings.countMin = tonumber(ac.settings.countMin or 1)
      ac.settings.countMax = tonumber(ac.settings.countMax or 3)
      ac.settings.cooldown = tonumber(ac.settings.cooldown or 3000)
    end
  end

  local npcs = payload.npcs or {}
  for _, npc in ipairs(npcs) do
    npc.model = tostring(npc.model or '')
    if npc.model == '' or not withinBounds(npc.coords) then
      TriggerClientEvent('okokNotify:Alert', src, 'Job Creator', 'Neplatné NPC.', 6000, 'error')
      return
    end
  end

  -- DB transakce
  local ok, err = pcall(function()
    MySQL.prepare.await([[
      INSERT INTO jobs (name, label) VALUES (?, ?)
      ON DUPLICATE KEY UPDATE label = VALUES(label)
    ]], { payload.name, payload.label })

    MySQL.prepare.await('DELETE FROM job_grades WHERE job_name = ?', { payload.name })
    MySQL.prepare.await('DELETE FROM job_garages WHERE job_name = ?', { payload.name })
    MySQL.prepare.await('DELETE FROM job_storages WHERE job_name = ?', { payload.name })
    MySQL.prepare.await('DELETE FROM job_personal_storages WHERE job_name = ?', { payload.name })
    MySQL.prepare.await('DELETE FROM job_actions WHERE job_name = ?', { payload.name })
    MySQL.prepare.await('DELETE FROM job_npcs WHERE job_name = ?', { payload.name })

    for _, g in ipairs(grades) do
      MySQL.prepare.await('INSERT INTO job_grades (job_name, grade, label, salary) VALUES (?, ?, ?, ?)', {
        payload.name, g.grade, g.label, g.salary
      })
    end

    for _, gg in ipairs(payload.garages or {}) do
      MySQL.prepare.await('INSERT INTO job_garages (job_name, coords, settings) VALUES (?, ?, ?)', {
        payload.name, json.encode(gg.coords), json.encode(gg.settings or {})
      })
    end

    for _, st in ipairs(payload.storages or {}) do
      local cap = tonumber(st.capacity or 200)
      MySQL.prepare.await('INSERT INTO job_storages (job_name, coords, capacity) VALUES (?, ?, ?)', {
        payload.name, json.encode(st.coords), cap
      })
    end

    for _, ps in ipairs(payload.personalStorages or {}) do
      MySQL.prepare.await('INSERT INTO job_personal_storages (job_name, coords) VALUES (?, ?)', {
        payload.name, json.encode(ps.coords)
      })
    end

    for _, ac in ipairs(actions) do
      MySQL.prepare.await('INSERT INTO job_actions (job_name, action_type, coords, settings) VALUES (?, ?, ?, ?)', {
        payload.name, ac.action_type, json.encode(ac.coords), json.encode(ac.settings)
      })
    end

    for _, npc in ipairs(npcs) do
      MySQL.prepare.await('INSERT INTO job_npcs (job_name, model, coords, heading, interactions) VALUES (?, ?, ?, ?, ?)', {
        payload.name, npc.model, json.encode(npc.coords), npc.coords.h or 0.0, json.encode(npc.interactions or {})
      })
    end

    MySQL.prepare.await('INSERT INTO job_audit (identifier, action, detail) VALUES (?, ?, ?)', {
      xPlayer.identifier, 'save_job', ('%s (%s)'):format(payload.label, payload.name)
    })
  end)

  if not ok then
    print('[jobcreator] DB error: '..tostring(err))
    TriggerClientEvent('okokNotify:Alert', src, 'Job Creator', 'Chyba při ukládání do DB.', 6000, 'error')
    if Config.Webhooks.Send.Cheaty then sendWebhook('DB chyba', ('%s: %s'):format(xPlayer.identifier, tostring(err)), Config.Webhooks.Colors.Error) end
    return
  end

  TriggerClientEvent('okokNotify:Alert', src, 'Job Creator', 'Job uložen!', 4000, 'success')
  if Config.Webhooks.Send.AdminSave then
    sendWebhook('Job uložen', ('%s uložil job %s (%s)'):format(xPlayer.identifier, payload.label, payload.name), Config.Webhooks.Colors.Success)
  end
end)

-- Akce pro hráče: načtení a provedení
RegisterNetEvent('jobcreator:requestActions', function()
  local src = source
  if rateLimit(src) then return end
  local xPlayer = ESX.GetPlayerFromId(src); if not xPlayer then return end
  local job = xPlayer.getJob() and xPlayer.getJob().name; if not job then return end
  local rows = MySQL.query.await('SELECT id, action_type, coords, settings FROM job_actions WHERE job_name = ?', { job }) or {}
  local actions = {}
  for _, r in ipairs(rows) do
    actions[#actions+1] = { id = r.id, action_type = r.action_type, coords = json.decode(r.coords), settings = json.decode(r.settings or '{}') }
  end
  TriggerClientEvent('jobcreator:receiveActions', src, actions)
end)

RegisterNetEvent('jobcreator:performAction', function(actionId)
  local src = source
  if rateLimit(src) then return end
  local xPlayer = ESX.GetPlayerFromId(src); if not xPlayer then return end
  actionId = tonumber(actionId); if not actionId then return end
  local row = MySQL.single.await('SELECT job_name, action_type, coords, settings FROM job_actions WHERE id = ?', { actionId })
  if not row then return end
  local job = xPlayer.getJob() and xPlayer.getJob().name; if job ~= row.job_name then return end
  local settings = json.decode(row.settings or '{}')
  local coords = json.decode(row.coords or '{}')
  TriggerClientEvent('jobcreator:checkDistance', src, actionId, coords, row.action_type, settings)
end)

RegisterNetEvent('jobcreator:distanceOk', function(actionId)
  local src = source
  if rateLimit(src) then return end
  local xPlayer = ESX.GetPlayerFromId(src); if not xPlayer then return end
  local row = MySQL.single.await('SELECT job_name, action_type, settings FROM job_actions WHERE id = ?', { tonumber(actionId) })
  if not row then return end
  local job = xPlayer.getJob() and xPlayer.getJob().name; if job ~= row.job_name then return end
  local s = json.decode(row.settings or '{}')

  if row.action_type == 'harvest' then
    local item = tostring(s.item or Config.ActionDefaults.harvest.item)
    if not Config.ItemWhitelist[item] then return end
    local count = math.random(tonumber(s.countMin or 1), tonumber(s.countMax or 3))
    xPlayer.addInventoryItem(item, count)
    TriggerClientEvent('okokNotify:Alert', src, 'Akce', ('Sesbíral jsi %dx %s.'):format(count, item), 3500, 'success')

  elseif row.action_type == 'process' then
    local from = tostring(s.from or Config.ActionDefaults.process.from)
    local to = tostring(s.to or Config.ActionDefaults.process.to)
    local fromCount = tonumber(s.fromCount or Config.ActionDefaults.process.count.from)
    local toCount = tonumber(s.toCount or Config.ActionDefaults.process.count.to)
    if xPlayer.getInventoryItem(from).count >= fromCount then
      xPlayer.removeInventoryItem(from, fromCount)
      xPlayer.addInventoryItem(to, toCount)
      TriggerClientEvent('okokNotify:Alert', src, 'Akce', ('Zpracováno %dx %s → %dx %s.'):format(fromCount, from, toCount, to), 3500, 'success')
    else
      TriggerClientEvent('okokNotify:Alert', src, 'Akce', 'Nemáš dost materiálu.', 3500, 'error')
    end

  elseif row.action_type == 'sell' then
    local item = tostring(s.item or Config.ActionDefaults.sell.item)
    local price = tonumber(s.price or Config.ActionDefaults.sell.price)
    if xPlayer.getInventoryItem(item).count >= 1 then
      xPlayer.removeInventoryItem(item, 1)
      xPlayer.addMoney(price)
      TriggerClientEvent('okokNotify:Alert', src, 'Akce', ('Prodal jsi 1x %s za $%d.'):format(item, price), 3500, 'success')
    else
      TriggerClientEvent('okokNotify:Alert', src, 'Akce', 'Nemáš zboží k prodeji.', 3500, 'error')
    end
  end
end)

-- NPC
RegisterNetEvent('jobcreator:requestNPCs', function()
  local src = source
  local xPlayer = ESX.GetPlayerFromId(src); if not xPlayer then return end
  local job = xPlayer.getJob() and xPlayer.getJob().name; if not job then return end
  local rows = MySQL.query.await('SELECT * FROM job_npcs WHERE job_name = ?', { job }) or {}
  for _, npc in ipairs(rows) do
    npc.coords = json.decode(npc.coords)
    npc.interactions = json.decode(npc.interactions or '[]')
  end
  TriggerClientEvent('jobcreator:spawnNPCs', src, rows)
end)

-- Garáže – spawn vozidel (s whitelistem)
RegisterNetEvent('jobcreator:spawnVehicle', function(garageId, model)
  local src = source
  if rateLimit(src) then return end
  local xPlayer = ESX.GetPlayerFromId(src); if not xPlayer then return end
  local job = xPlayer.getJob() and xPlayer.getJob().name; if not job then return end
  model = tostring(model or ''):lower(); if #model < 3 then return end

  local row = MySQL.single.await('SELECT coords FROM job_garages WHERE id = ? AND job_name = ?', { tonumber(garageId), job })
  if not row then return end

  local allowed = Config.GarageVehicleWhitelist[job] or {}
  local ok = false; for _, m in ipairs(allowed) do if m:lower() == model then ok = true break end end
  if not ok then
    TriggerClientEvent('okokNotify:Alert', src, 'Garáž', 'Model není povolen!', 5000, 'error')
    if Config.Webhooks.Send.Cheaty then
      sendWebhook('Nepovolený spawn', ('%s se pokusil o model %s v jobu %s'):format(xPlayer.identifier, model, job), Config.Webhooks.Colors.Warn)
    end
    return
  end

  TriggerClientEvent('jobcreator:doSpawnVehicle', src, json.decode(row.coords), model)
  if Config.Webhooks.Send.VehicleSpawn then
    sendWebhook('Spawn vozidla', ('%s spawnul %s (job %s)'):format(xPlayer.identifier, model, job), Config.Webhooks.Colors.Info)
  end
end)

-- Sklady otevření
RegisterNetEvent('jobcreator:openSharedStorage', function(storageId)
  local src = source
  if rateLimit(src) then return end
  if not Config.UseAddonInventory then return end
  local xPlayer = ESX.GetPlayerFromId(src); if not xPlayer then return end
  local job = xPlayer.getJob() and xPlayer.getJob().name; if not job then return end
  local row = MySQL.single.await('SELECT id FROM job_storages WHERE id = ? AND job_name = ?', { tonumber(storageId), job })
  if not row then return end
  local invName = ('society_%s_storage_%d'):format(job, row.id)
  TriggerClientEvent('jobcreator:openAddonInventory', src, invName, ('Sklad %s #%d'):format(job, row.id))
end)

RegisterNetEvent('jobcreator:openPersonalStorage', function(psId)
  local src = source
  if rateLimit(src) then return end
  if not Config.UseAddonInventory then return end
  local xPlayer = ESX.GetPlayerFromId(src); if not xPlayer then return end
  local job = xPlayer.getJob() and xPlayer.getJob().name; if not job then return end
  local row = MySQL.single.await('SELECT id FROM job_personal_storages WHERE id = ? AND job_name = ?', { tonumber(psId), job })
  if not row then return end
  local invName = ('jobpers_%s_%d_%s'):format(job, row.id, xPlayer.identifier)
  TriggerClientEvent('jobcreator:openAddonInventory', src, invName, ('Osobní sklad #%d'):format(row.id))
end)

-- Úklid tokenů
AddEventHandler('playerDropped', function()
  Tokens[source] = nil
end)