-- client/main.lua
local ESX = exports['es_extended']:getSharedObject()
local isOpen, sessionToken = false, nil
local actions, lastUse = {}, {}
local spawnedNPCs, targetIds = {}, {}

RegisterNetEvent('jobcreator:openUI', function(token)
  sessionToken = token
  SetNuiFocus(true, true)
  isOpen = true
  SendNUIMessage({ action = 'open', token = token, npcPresets = Config.NPCPresets })
end)

-- NUI callbacks
RegisterNUICallback('close', function(_, cb)
  isOpen = false
  SetNuiFocus(false, false)
  cb('ok')
end)

RegisterNUICallback('getCoords', function(_, cb)
  local ped = PlayerPedId()
  local pos = GetEntityCoords(ped)
  local heading = GetEntityHeading(ped)
  cb({ x = pos.x + 0.0, y = pos.y + 0.0, z = pos.z + 0.0, h = heading + 0.0 })
end)

RegisterNUICallback('saveAll', function(data, cb)
  TriggerServerEvent('jobcreator:saveAll', data, sessionToken)
  cb('ok')
end)

RegisterNUICallback('getJobResources', function(data, cb)
  ESX.TriggerServerCallback('jobcreator:getJobResources', function(res)
    cb(res or { storages={}, garages={}, actions={}, vehicles={} })
  end, data.jobName or '')
end)

-- Načtení akcí a NPC po připojení / změně jobu
CreateThread(function()
  while not ESX.GetPlayerData().job do Wait(500) end
  TriggerServerEvent('jobcreator:requestActions')
  TriggerServerEvent('jobcreator:requestNPCs')
end)

RegisterNetEvent('esx:setJob', function()
  TriggerServerEvent('jobcreator:requestActions')
  TriggerServerEvent('jobcreator:requestNPCs')
end)

RegisterNetEvent('jobcreator:receiveActions', function(list)
  actions = list or {}
end)

-- Markery a interakce akcí
CreateThread(function()
  while true do
    local wait = 1000
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    for _, a in ipairs(actions) do
      local v = a.coords
      local dist = #(pos - vector3(v.x, v.y, v.z))
      if dist < 25.0 then
        wait = 0
        DrawMarker(1, v.x, v.y, v.z - 1.0, 0.0, 0.0, 0.0, 0, 0, 0, 1.2, 1.2, 0.8, 120, 130, 255, 120, false, false, 2, false, nil, nil, false)
        if dist < 1.8 then
          DrawTxt3D(v.x, v.y, v.z + 0.35, "[E] " .. (a.action_type == 'harvest' and 'Sběr' or a.action_type == 'process' and 'Zpracovat' or 'Prodat'))
          if IsControlJustPressed(0, 38) then
            local now = GetGameTimer()
            if not lastUse[a.id] or now - lastUse[a.id] > 1500 then
              lastUse[a.id] = now
              TriggerServerEvent('jobcreator:performAction', a.id)
            end
          end
        end
      end
    end
    Wait(wait)
  end
end)

-- Server žádá kontrolu vzdálenosti a provedení animace
RegisterNetEvent('jobcreator:checkDistance', function(actionId, coords, actionType, settings)
  local ped = PlayerPedId()
  local pos = GetEntityCoords(ped)
  if #(pos - vector3(coords.x, coords.y, coords.z)) > 2.5 then
    TriggerEvent('chat:addMessage', { args = { '^1Akce přerušena: jsi daleko.' } })
    return
  end

  -- Animace dle configu
  local anim = Config.ActionAnimations[actionType] or { scenario = 'WORLD_HUMAN_STAND_IMPATIENT', time = 2000, freeze = false }
  if anim.freeze then
    FreezeEntityPosition(ped, true)
    DisableAllControlActions(0)
  end
  TaskStartScenarioInPlace(ped, anim.scenario, 0, true)
  Wait(math.min(anim.time, 8000))
  ClearPedTasks(ped)
  if anim.freeze then
    FreezeEntityPosition(ped, false)
    EnableAllControlActions(0)
  end

  TriggerServerEvent('jobcreator:distanceOk', actionId)
end)

-- NPC spawn s ox_target
RegisterNetEvent('jobcreator:spawnNPCs', function(list)
  -- cleanup
  for i, ped in ipairs(spawnedNPCs) do
    if DoesEntityExist(ped) then
      if targetIds[i] then pcall(function() exports.ox_target:removeLocalEntity(ped, targetIds[i]) end) end
      DeletePed(ped)
    end
  end
  spawnedNPCs, targetIds = {}, {}

  for _, npc in ipairs(list) do
    local model = joaat(npc.model)
    RequestModel(model)
    while not HasModelLoaded(model) do Wait(0) end
    local ped = CreatePed(4, model, npc.coords.x, npc.coords.y, npc.coords.z, npc.heading or 0.0, false, true)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)

    local options = {{
      name = ('npc_%d_root'):format(npc.id),
      icon = 'fa-solid fa-hand',
      label = 'Interakce',
      onSelect = function()
        -- Jednoduché menu: vykonáme první interakci
        for _, act in ipairs(npc.interactions or {}) do
          if act.type == 'open_storage' then
            TriggerServerEvent('jobcreator:openSharedStorage', act.id)
          elseif act.type == 'spawn_vehicle' then
            TriggerServerEvent('jobcreator:spawnVehicle', act.garageId, act.model)
          elseif act.type == 'start_action' then
            TriggerServerEvent('jobcreator:performAction', act.actionId)
          end
        end
      end
    }}

    local tid = exports.ox_target:addLocalEntity(ped, options)
    table.insert(spawnedNPCs, ped)
    table.insert(targetIds, tid)
  end
end)

-- Addon inventář – sem napoj svůj inventářní UI
RegisterNetEvent('jobcreator:openAddonInventory', function(inventoryName, title)
  TriggerEvent('chat:addMessage', { args = { ('^2Otevírám sklad: %s (%s)'):format(title, inventoryName) } })
  -- Zde napoj např. esx_addoninventory/ox_inventory
end)

-- UI helpers
function DrawTxt3D(x, y, z, text)
  SetTextScale(0.32, 0.32)
  SetTextFont(4)
  SetTextProportional(1)
  SetTextColour(255, 255, 255, 215)
  SetTextEntry("STRING")
  SetTextCentre(true)
  AddTextComponentString(text)
  SetDrawOrigin(x, y, z, 0)
  DrawText(0.0, 0.0)
  local factor = (string.len(text)) / 300
  DrawRect(0.0, 0.0125, 0.017 + factor, 0.03, 41, 11, 41, 68)
  ClearDrawOrigin()
end