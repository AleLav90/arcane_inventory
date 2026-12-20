InvClient = {}
InvClient.PlayerData = {}
InvClient.PlayerLoaded = false
InvClient.Equipment = {}

local inventoryOpen = false
local inventoryBusy = false
local smartSelecting = false
local externalBusyUntil = 0
local lastCloseTimestamp = 0
local lastToggleTimestamp = 0
local activeWeaponName = nil
local activeWeaponSlot = nil
local activeWeaponAttachments = {}
local pendingShotsFired = 0
local lastEmptyClickNotify = 0
local syncActiveWeaponAmmo
local worldDrops = {}
local spawnedDropProps = {}
local currentSecondaryId = nil
local currentSecondaryEmpty = false
local openedLootSessionId = nil
local openedLootSessionEmpty = false

local function mergeIncomingPlayerData(pData)
    local prevAmmoTotals = InvClient.PlayerData and InvClient.PlayerData.ammoTotals or nil
    local prevKeyring = InvClient.PlayerData and InvClient.PlayerData.keyring or nil
    InvClient.PlayerData = pData or {}
    if InvClient.PlayerData.ammoTotals == nil and prevAmmoTotals ~= nil then
        InvClient.PlayerData.ammoTotals = prevAmmoTotals
    end
    if InvClient.PlayerData.keyring == nil and prevKeyring ~= nil then
        InvClient.PlayerData.keyring = prevKeyring
    end
end

function InvClient.GetActiveWeaponName()
    return activeWeaponName
end

function InvClient.GetActiveWeaponHash()
    return activeWeaponName and joaat(activeWeaponName) or nil
end

CreateThread(function()
    Wait(200)
    if GetResourceState('arcane_core') == 'started' then
        local ok, pData = pcall(function()
            return exports['arcane_core']:GetPlayerData()
        end)
        if ok and pData and pData.identifier then
            mergeIncomingPlayerData(pData)
            InvClient.PlayerLoaded = true
            if InvClient.Equipment and InvClient.Equipment.OnPlayerDataSynced then
                InvClient.Equipment.OnPlayerDataSynced(InvClient.PlayerData, true)
            end
            SendNUIMessage({ action = 'syncPlayerData', player = InvClient.PlayerData })
        end
    end
end)

RegisterNetEvent('arcane:client:playerLoaded', function(pData)
    mergeIncomingPlayerData(pData)
    InvClient.PlayerLoaded = true
    if InvClient.Equipment and InvClient.Equipment.OnPlayerDataSynced then
        InvClient.Equipment.OnPlayerDataSynced(InvClient.PlayerData, true)
    end
    SendNUIMessage({ action = 'syncPlayerData', player = InvClient.PlayerData })
end)

RegisterNetEvent('arcane:client:playerUpdated', function(pData)
    mergeIncomingPlayerData(pData)
    if InvClient.Equipment and InvClient.Equipment.OnPlayerDataSynced then
        InvClient.Equipment.OnPlayerDataSynced(InvClient.PlayerData, false)
    end
    if syncActiveWeaponAmmo then syncActiveWeaponAmmo() end
    local resolvedLayout = InvClient.ResolveMergedUILayout and InvClient.ResolveMergedUILayout(InvClient.PlayerData and InvClient.PlayerData.uiLayout) or nil
    SendNUIMessage({
        action = 'syncPlayerData',
        player = InvClient.PlayerData,
        uiLayout = resolvedLayout,
        defaultTheme = (InvConfig and InvConfig.DefaultTheme) or 'default'
    })
end)

RegisterNetEvent('arcane_inventory:client:syncPlayer', function(pData)
    mergeIncomingPlayerData(pData)
    InvClient.PlayerLoaded = true
    if InvClient.Equipment and InvClient.Equipment.OnPlayerDataSynced then
        InvClient.Equipment.OnPlayerDataSynced(InvClient.PlayerData, false)
    end
    if syncActiveWeaponAmmo then syncActiveWeaponAmmo() end
    local resolvedLayout = InvClient.ResolveMergedUILayout and InvClient.ResolveMergedUILayout(InvClient.PlayerData and InvClient.PlayerData.uiLayout) or nil
    SendNUIMessage({
        action = 'syncPlayerData',
        player = InvClient.PlayerData,
        uiLayout = resolvedLayout,
        defaultTheme = (InvConfig and InvConfig.DefaultTheme) or 'default'
    })
end)

CreateThread(function()
    local lastHotbarVisible = nil
    while true do
        Wait(400)
        if InvClient.PlayerLoaded then
            local showBar = (not IsPauseMenuActive())
                and (not LocalPlayer.state['arcane:inCharCreator'])
                and (not LocalPlayer.state['arcane:inPauseMenu'])
                and (not inventoryOpen)
            if showBar ~= lastHotbarVisible then
                lastHotbarVisible = showBar
                SendNUIMessage({
                    action = 'setHotbarVisible',
                    visible = showBar
                })
            end
        end
    end
end)

local function updateSecondaryTracking(sec)
    if not sec then return end
    currentSecondaryId = sec.id
    currentSecondaryEmpty = (next(sec.items or {}) == nil)
    if type(sec.id) == 'string' and sec.id:sub(1, 5) == 'loot_' then
        openedLootSessionId = sec.id
        openedLootSessionEmpty = currentSecondaryEmpty
    end
end

local function notify(msg, nType, duration)
    InvLocale.notify({
        title = 'Inventario',
        description = msg,
        type = nType or 'inform',
        duration = duration or 4000,
        position = 'top-right'
    })
end

local function isExternalInventoryBusy()
    if GetGameTimer() < externalBusyUntil then
        return true
    end
    if lib and lib.progressActive and lib.progressActive() then
        return true
    end
    if GetResourceState('arcane_scavenge') == 'started' then
        local ok, scavenging = pcall(function()
            return exports['arcane_scavenge']:IsScavenging()
        end)
        if ok and scavenging == true then
            return true
        end
    end
    return false
end

function InvClient.IsBusy()
    return inventoryOpen or inventoryBusy or smartSelecting or isExternalInventoryBusy()
end

function InvClient.SetExternalBusy(active, maxDurationMs)
    if active then
        externalBusyUntil = GetGameTimer() + (tonumber(maxDurationMs) or 8000)
    else
        externalBusyUntil = 0
    end
end

function InvClient.IsInventoryOpen()
    return inventoryOpen
end

function InvClient.ApplyServerPlayerSync(pData)
    if pData then
        mergeIncomingPlayerData(pData)
        if syncActiveWeaponAmmo then syncActiveWeaponAmmo() end
    end
end

function InvClient.CloseInventory()
    lastCloseTimestamp = GetGameTimer()
    inventoryBusy = false
    smartSelecting = false
    externalBusyUntil = 0
    if InvClient.Trade and InvClient.Trade.OnInventoryForcedClose then
        InvClient.Trade.OnInventoryForcedClose()
    end
    if not inventoryOpen then return end
    inventoryOpen = false
    if InvClient.Studio and InvClient.Studio.Close then
        InvClient.Studio.Close()
    end
    SetNuiFocus(false, false)
    InvClient.Equipment.StopPreviewCamera()
    SendNUIMessage({ action = 'closeInventory' })
    TriggerEvent('arcane:client:inventoryState', false)
    local closedId = openedLootSessionId or currentSecondaryId
    local closedEmpty = openedLootSessionId and openedLootSessionEmpty or currentSecondaryEmpty
    openedLootSessionId = nil
    openedLootSessionEmpty = false
    currentSecondaryId = nil
    currentSecondaryEmpty = false
    TriggerEvent('arcane:client:inventoryClosed', closedId, closedEmpty)
end

function InvClient.OpenInventory(stashId, vehicleStoragePayload, opts)
    opts = type(opts) == 'table' and opts or {}
    if not InvClient.PlayerLoaded then return false end
    if LocalPlayer.state['arcane:inCharCreator'] then return false end

    if inventoryOpen and not opts.forceReplace then
        return false
    end
    if inventoryBusy and not opts.allowWhileBusy then
        return false
    end

    if (InvClient.PlayerData and (InvClient.PlayerData.isDead or InvClient.PlayerData.isDowned))
        or LocalPlayer.state['arcane:isDead']
    then
        notify('Non puoi aprire lo zaino in queste condizioni!', 'error')
        return false
    end

    inventoryBusy = true
    if InvClient.Equipment and InvClient.Equipment.FlushPendingArmorDamage then
        InvClient.Equipment.FlushPendingArmorDamage(true)
    end
    local ctx = nil
    local ped = PlayerPedId()

    local okFetch, fetchErr = pcall(function()
        if vehicleStoragePayload then
            ctx = lib.callback.await('arcane_inventory:openVehicleStorage', false, vehicleStoragePayload)
        elseif not stashId and InvConfig.VehicleStorage and InvConfig.VehicleStorage.EnableGloveboxInVehicle and IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if veh and veh > 0 and DoesEntityExist(veh) then
                local plate = GetVehicleNumberPlateText(veh)
                ctx = lib.callback.await('arcane_inventory:openVehicleStorage', false, {
                    kind = 'glovebox',
                    plate = plate,
                    vehClass = GetVehicleClass(veh)
                })
            end
        end

        if vehicleStoragePayload and not ctx then return end
        if not ctx then
            ctx = lib.callback.await('arcane_inventory:openContext', false, stashId)
        end
    end)

    inventoryBusy = false
    externalBusyUntil = 0

    if not okFetch then
        print(('[arcane_inventory] Apertura inventario: %s'):format(tostring(fetchErr)))
        notify('Impossibile caricare il contenitore.', 'error')
    end
    if not okFetch or not ctx then
        return false
    end

    if inventoryOpen and not opts.forceReplace then
        return false
    end
    if (InvClient.PlayerData and (InvClient.PlayerData.isDead or InvClient.PlayerData.isDowned))
        or LocalPlayer.state['arcane:isDead']
    then
        return false
    end

    updateSecondaryTracking(ctx.secondary)
    local resolvedLayout = InvClient.ResolveMergedUILayout and InvClient.ResolveMergedUILayout(ctx.player and ctx.player.uiLayout) or nil
    inventoryOpen = true
    SetNuiFocus(true, true)
    TriggerEvent('arcane:client:inventoryState', true)
    InvClient.Equipment.StartPreviewCamera()
    SendNUIMessage({
        action = 'openInventory',
        player = ctx.player,
        secondary = ctx.secondary,
        skillsDef = ctx.skillsDef,
        uiLayout = resolvedLayout,
        defaultTheme = (InvConfig and InvConfig.DefaultTheme) or 'default'
    })
    return true
end

function InvClient.IsOpen()
    return inventoryOpen
end

local function computeCandidateScore(pCoords, pFwd, dist, targetCoords, isCorpse)
    local anglePenalty = 0.25
    if targetCoords and targetCoords.x and targetCoords.y then
        local dx = targetCoords.x - pCoords.x
        local dy = targetCoords.y - pCoords.y
        local hLen = math.sqrt(dx * dx + dy * dy)
        if hLen > 0.18 then
            local dot = ((dx / hLen) * pFwd.x) + ((dy / hLen) * pFwd.y)
            anglePenalty = (1.0 - dot) * 0.55
        else
            anglePenalty = 0.0
        end
    end
    local typePenalty = isCorpse and 0.35 or 0.0
    return (tonumber(dist) or 99.0) + anglePenalty + typePenalty
end

local function findNearestGroundDropCandidate(pCoords, pFwd)
    local maxD = InvConfig.DropInteractDistance or 2.5
    local bestId, bestDist, bestCoords, bestScore = nil, maxD, nil, math.huge
    for id, d in pairs(worldDrops) do
        if d and d.coords then
            local c = vec3(d.coords.x, d.coords.y, d.coords.z)
            local dist = #(pCoords - c)
            if dist <= maxD then
                local sc = computeCandidateScore(pCoords, pFwd, dist, c, false)
                if sc < bestScore then
                    bestScore = sc
                    bestDist = dist
                    bestId = id
                    bestCoords = c
                end
            end
        end
    end
    if bestId then
        return { dist = bestDist, dropId = bestId, coords = bestCoords, score = bestScore }
    end
    return nil
end

function InvClient.SmartOpenInventory()
    if not InvClient.PlayerLoaded then return end
    if LocalPlayer.state['arcane:inCharCreator'] then return end
    if InvClient.IsBusy() then return end

    if (InvClient.PlayerData and (InvClient.PlayerData.isDead or InvClient.PlayerData.isDowned))
        or LocalPlayer.state['arcane:isDead']
    then
        notify('Non puoi aprire lo zaino in queste condizioni!', 'error')
        return
    end

    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        InvClient.OpenInventory()
        return
    end

    local pCoords = GetEntityCoords(ped)
    local pFwd = GetEntityForwardVector(ped)
    local candidates = {}

    if InvClient.Trade and InvClient.Trade.GetNearestSearchablePlayerCandidate then
        local pSearch = InvClient.Trade.GetNearestSearchablePlayerCandidate(pCoords)
        if pSearch and pSearch.dist then
            candidates[#candidates + 1] = {
                dist = pSearch.dist,
                score = computeCandidateScore(pCoords, pFwd, pSearch.dist, pSearch.coords, false),
                open = function()
                    return InvClient.Trade.TriggerDirectPlayerSearch(pSearch.targetId, pSearch.state)
                end
            }
        end
    end

    local dropCand = findNearestGroundDropCandidate(pCoords, pFwd)
    if dropCand then
        candidates[#candidates + 1] = {
            dist = dropCand.dist,
            score = dropCand.score,
            open = function()
                return InvClient.OpenInventory(dropCand.dropId, nil, { allowWhileBusy = true })
            end
        }
    end

    if InvClient.GetNearestWorldStashCandidate then
        local wsCand = InvClient.GetNearestWorldStashCandidate()
        if wsCand and wsCand.dist then
            candidates[#candidates + 1] = {
                dist = wsCand.dist,
                score = computeCandidateScore(pCoords, pFwd, wsCand.dist, wsCand.coords, false),
                open = function()
                    return InvClient.OpenWorldStashByIndex(wsCand.index)
                end
            }
        end
    end

    if GetResourceState('arcane_building') == 'started' then
        local ok, bCand = pcall(function()
            return exports['arcane_building']:GetNearestStorageCandidate()
        end)
        if ok and type(bCand) == 'table' and bCand.dist and bCand.structureId then
            candidates[#candidates + 1] = {
                dist = bCand.dist,
                score = computeCandidateScore(pCoords, pFwd, bCand.dist, bCand.coords, false),
                open = function()
                    local okOpen, opened = pcall(function()
                        return exports['arcane_building']:OpenStorageStructure(bCand.structureId)
                    end)
                    return okOpen and opened == true
                end
            }
        end
    end

    local vehicleHandled = false
    if GetResourceState('arcane_scavenge') == 'started' then
        local ok, sCand = pcall(function()
            return exports['arcane_scavenge']:GetNearestScavengeCandidate()
        end)
        if ok and type(sCand) == 'table' and sCand.dist then
            vehicleHandled = sCand.category == 'vehicle_trunk' or sCand.category == 'car_wreck'
            candidates[#candidates + 1] = {
                dist = sCand.dist,
                score = computeCandidateScore(pCoords, pFwd, sCand.dist, sCand.coords, sCand.isCorpse == true),
                open = function()
                    local okTrig, handled = pcall(function()
                        return exports['arcane_scavenge']:TriggerNearestScavenge(sCand.uniqueKey)
                    end)
                    return okTrig and handled == true
                end
            }
        end
    end

    if GetResourceState('arcane_admin') == 'started' then
        local ok, aCand = pcall(function()
            return exports['arcane_admin']:GetNearestSupplyDropCandidate()
        end)
        if ok and type(aCand) == 'table' and aCand.dist and aCand.containerId then
            candidates[#candidates + 1] = {
                dist = aCand.dist,
                score = computeCandidateScore(pCoords, pFwd, aCand.dist, aCand.coords, false),
                open = function()
                    return InvClient.OpenInventory(aCand.containerId, nil, { allowWhileBusy = true })
                end
            }
        end
    end

    local npcLootRes = (GetResourceState('arcane_companions') == 'started' and 'arcane_companions')
        or (GetResourceState('arcane_ai_living_npc') == 'started' and 'arcane_ai_living_npc')
        or nil
    if npcLootRes then
        local ok, eCand = pcall(function()
            return exports[npcLootRes]:GetNearestLootCandidate()
        end)
        if ok and type(eCand) == 'table' and eCand.dist and eCand.id then
            candidates[#candidates + 1] = {
                dist = eCand.dist,
                score = computeCandidateScore(pCoords, pFwd, eCand.dist, eCand.coords, eCand.id == 'fallback_corpse'),
                open = function()
                    local okTrig, handled = pcall(function()
                        return exports[npcLootRes]:TriggerNearestLoot(eCand.id)
                    end)
                    return okTrig and handled == true
                end
            }
        end
    end

    if not vehicleHandled and InvClientBridge and InvClientBridge.GetNearestVehicleTrunkCandidate then
        local tCand = InvClientBridge.GetNearestVehicleTrunkCandidate(pCoords)
        if tCand and tCand.veh and tCand.dist then
            candidates[#candidates + 1] = {
                dist = tCand.dist,
                score = computeCandidateScore(pCoords, pFwd, tCand.dist, tCand.coords, false),
                open = function()
                    return InvClientBridge.OpenVehicleTrunk(tCand.veh)
                end
            }
        end
    end

    table.sort(candidates, function(a, b)
        if math.abs((a.score or a.dist) - (b.score or b.dist)) > 0.01 then
            return (a.score or a.dist) < (b.score or b.dist)
        end
        return a.dist < b.dist
    end)

    if #candidates > 0 then
        smartSelecting = true
        local okOpen, handled = pcall(candidates[1].open)
        smartSelecting = false
        if okOpen and handled then
            return
        end
        if not inventoryOpen and not inventoryBusy and not isExternalInventoryBusy() then
            InvClient.OpenInventory('__personal__')
        end
        return
    end

    InvClient.OpenInventory('__personal__')
end

local function handleInventoryToggleKey()
    local now = GetGameTimer()
    if (now - lastToggleTimestamp) < 320 then
        return
    end

    if inventoryOpen then
        lastToggleTimestamp = now
        InvClient.CloseInventory()
        return
    end

    if (now - lastCloseTimestamp) < 420 then
        return
    end

    if InvClient.IsBusy() then
        return
    end

    lastToggleTimestamp = now
    InvClient.SmartOpenInventory()
end

RegisterCommand('+arcane_inv', function()
    handleInventoryToggleKey()
end, false)
RegisterCommand('-arcane_inv', function() end, false)
RegisterKeyMapping('+arcane_inv', InvLocale.text('Apri Zaino / Inventario Vicino'), 'keyboard', InvConfig.OpenKey or 'TAB')

RegisterCommand('+arcane_inv_alt', function()
    handleInventoryToggleKey()
end, false)
RegisterCommand('-arcane_inv_alt', function() end, false)
RegisterKeyMapping('+arcane_inv_alt', InvLocale.text('Apri Zaino / Inventario Vicino (Alt)'), 'keyboard', InvConfig.SecondaryOpenKey or 'F2')

for i = 1, (InvConfig.HotbarSlots or 5) do
    local cmdName = ('+arcane_hotbar_%d'):format(i)
    RegisterCommand(cmdName, function()
        if inventoryOpen or not InvClient.PlayerLoaded or LocalPlayer.state['arcane:inCharCreator'] then return end
        if IsPauseMenuActive() then return end
        SendNUIMessage({ action = 'flashHotbar', slot = i })
        TriggerServerEvent('arcane_inventory:server:useSlot', i)
    end, false)
    RegisterCommand(('-arcane_hotbar_%d'):format(i), function() end, false)
    RegisterKeyMapping(cmdName, InvLocale.text(('Usa Slot Rapido %d'):format(i)), 'keyboard', tostring(i))
end

local BlockedWeaponControls = {
    14, 15, 16, 17,
    37,
    99, 100,
    157, 158, 159, 160,
    161, 162, 163, 164, 165
}

local function getClientAvailableAmmo(ammoItem)
    if not ammoItem then return 0 end
    local pData = InvClient.PlayerData
    if pData and type(pData.ammoTotals) == 'table' and pData.ammoTotals[ammoItem] ~= nil then
        return math.max(0, tonumber(pData.ammoTotals[ammoItem]) or 0)
    end
    local total = 0
    if pData and type(pData.inventory) == 'table' then
        for _, it in pairs(pData.inventory) do
            if type(it) == 'table' and it.name == ammoItem then
                total = total + (tonumber(it.count) or 0)
            end
        end
    end
    return total
end

local function playerStillOwnsWeapon(weaponName)
    local inv = InvClient.PlayerData and InvClient.PlayerData.inventory
    if type(inv) ~= 'table' then return true end
    for _, it in pairs(inv) do
        if type(it) == 'table' and it.name == weaponName and (tonumber(it.count) or 0) > 0 then
            local dur = it.metadata and tonumber(it.metadata.durability)
            if dur == nil or dur > 0 then
                return true
            end
        end
    end
    return false
end

local function flushPendingWeaponAmmo(weaponToFlush)
    local wName = weaponToFlush or activeWeaponName
    if not wName or pendingShotsFired <= 0 then return end
    local toSync = pendingShotsFired
    pendingShotsFired = 0

    local def = GetItemDefinition(wName)
    if def and def.ammoItem then
        local cur = getClientAvailableAmmo(def.ammoItem)
        InvClient.PlayerData.ammoTotals = InvClient.PlayerData.ammoTotals or {}
        InvClient.PlayerData.ammoTotals[def.ammoItem] = math.max(0, cur - toSync)
    end

    CreateThread(function()
        local newServerTotal = lib.callback.await('arcane_inventory:consumeWeaponAmmo', false, wName, toSync)
        if def and def.ammoItem and type(newServerTotal) == 'number' then
            InvClient.PlayerData.ammoTotals = InvClient.PlayerData.ammoTotals or {}
            InvClient.PlayerData.ammoTotals[def.ammoItem] = newServerTotal
        end
        if activeWeaponName == wName and syncActiveWeaponAmmo then
            syncActiveWeaponAmmo()
        end
    end)
end

syncActiveWeaponAmmo = function()
    if not activeWeaponName then return end
    local def = GetItemDefinition(activeWeaponName)
    if not def or not def.ammoItem then return end

    local ped = PlayerPedId()
    local wHash = joaat(activeWeaponName)
    if not HasPedGotWeapon(ped, wHash, false) or IsPedReloading(ped) then return end

    local serverTotal = getClientAvailableAmmo(def.ammoItem)
    local expectedTotal = math.max(0, serverTotal - pendingShotsFired)
    local currentTotal = GetAmmoInPedWeapon(ped, wHash)

    if currentTotal ~= expectedTotal then
        SetPedAmmo(ped, wHash, expectedTotal)
    end
end

local function requestWeaponReload(showFeedback)
    if not activeWeaponName then
        if showFeedback then
            notify('Impugna prima un\'arma compatibile per ricaricare.', 'inform', 2200)
        end
        return
    end

    local def = GetItemDefinition(activeWeaponName)
    if not def or not def.ammoItem then return end

    local ped = PlayerPedId()
    local wHash = joaat(activeWeaponName)
    if not HasPedGotWeapon(ped, wHash, false) or IsPedReloading(ped) then return end

    syncActiveWeaponAmmo()

    local totalAmmo = GetAmmoInPedWeapon(ped, wHash)
    local _, clipAmmo = GetAmmoInClip(ped, wHash)
    local maxClip = GetMaxAmmoInClip(ped, wHash, true)
    if maxClip <= 0 then return end

    if totalAmmo <= 0 then
        if showFeedback then
            notify('Nessuna munizione disponibile nello zaino!', 'error', 2000)
        end
        return
    end

    if clipAmmo >= maxClip then
        if showFeedback then
            notify('Caricatore già pieno.', 'inform', 1800)
        end
        return
    end

    if totalAmmo <= clipAmmo then
        if showFeedback then
            notify('Non hai altre munizioni di riserva oltre a quelle nel caricatore.', 'inform', 2200)
        end
        return
    end

    SetTimeout(80, function()
        if not activeWeaponName then return end
        local p = PlayerPedId()
        if IsPedReloading(p) then return end
        local _, curClip = GetAmmoInClip(p, wHash)
        if curClip > clipAmmo then return end

        TaskReloadWeapon(p, true)
        SetTimeout(140, function()
            if not activeWeaponName then return end
            local p2 = PlayerPedId()
            if IsPedReloading(p2) then return end
            local _, curClip2 = GetAmmoInClip(p2, wHash)
            if curClip2 > clipAmmo then return end

            MakePedReload(p2)
            SetTimeout(180, function()
                if not activeWeaponName then return end
                local p3 = PlayerPedId()
                local _, curClip3 = GetAmmoInClip(p3, wHash)
                if not IsPedReloading(p3) and curClip3 <= clipAmmo then
                    RefillAmmoInstantly(p3)
                end
            end)
        end)
    end)
end

RegisterCommand('+arcane_weapon_reload', function()
    if not inventoryOpen and activeWeaponName then
        requestWeaponReload(false)
    end
end, false)
RegisterCommand('-arcane_weapon_reload', function() end, false)
RegisterKeyMapping('+arcane_weapon_reload', InvLocale.text('Ricarica Arma Impugnata'), 'keyboard', 'R')

CreateThread(function()
    SetWeaponsNoAutoswap(true)
    local cachedWName = nil
    local cachedWDef = nil
    local cachedWHash = 0
    -- These controls must stay disabled every frame, even when unarmed.
    local DisableControlAction, HudWeaponWheelIgnoreSelection = DisableControlAction, HudWeaponWheelIgnoreSelection

    while true do
        Wait(0)
        HudWeaponWheelIgnoreSelection()
        for i = 1, #BlockedWeaponControls do
            DisableControlAction(0, BlockedWeaponControls[i], true)
        end

        if activeWeaponName then
            local ped = PlayerPedId()
            if IsPedArmed(ped, 6) then
                DisableControlAction(0, 140, true)
                DisableControlAction(0, 141, true)
                DisableControlAction(0, 142, true)
                DisableControlAction(0, 263, true)
                DisableControlAction(0, 264, true)
            end

            if activeWeaponName ~= cachedWName then
                cachedWName = activeWeaponName
                cachedWDef = GetItemDefinition(activeWeaponName)
                cachedWHash = joaat(activeWeaponName)
                local initPed = ped
                SetWeaponsNoAutoswap(true)
                SetPedCanSwitchWeapon(initPed, false)
                SetPedConfigFlag(initPed, 48, true)
            end

            if IsPedShooting(ped) then
                pendingShotsFired = pendingShotsFired + 1
            end

            if cachedWDef and cachedWDef.ammoItem and HasPedGotWeapon(ped, cachedWHash, false) then
                local totalAmmo = GetAmmoInPedWeapon(ped, cachedWHash)
                local _, clipAmmo
                if totalAmmo > 0 then _, clipAmmo = GetAmmoInClip(ped, cachedWHash) end

                if totalAmmo <= 0 then
                    DisableControlAction(0, 24, true)
                    DisableControlAction(0, 257, true)
                    if not inventoryOpen and IsDisabledControlJustPressed(0, 24) then
                        syncActiveWeaponAmmo()
                        if GetAmmoInPedWeapon(ped, cachedWHash) > 0 then
                            requestWeaponReload(false)
                        else
                            local now = GetGameTimer()
                            if (now - lastEmptyClickNotify) > 1800 then
                                lastEmptyClickNotify = now
                                PlaySoundFrontend(-1, 'Place_Prop_Fail', 'DLC_Dmod_Prop_Editor_Sounds', false)
                                notify('Arma scarica! Nessuna munizione disponibile.', 'error', 1800)
                            end
                        end
                    end
                elseif clipAmmo <= 0 and not IsPedReloading(ped) then
                    DisableControlAction(0, 24, true)
                    DisableControlAction(0, 257, true)
                    if not inventoryOpen and IsDisabledControlJustPressed(0, 24) then
                        requestWeaponReload(false)
                    end
                end
            end
        elseif cachedWName ~= nil then
            cachedWName = nil
            cachedWDef = nil
            cachedWHash = 0
        end
    end
end)

local function applyWeaponAttachmentsToPed(ped, weaponName, attachmentsMap)
    if not ped or ped <= 0 or not DoesEntityExist(ped) or not weaponName then return end
    local wHash = joaat(weaponName)
    if not HasPedGotWeapon(ped, wHash, false) then return end
    local sup = GetWeaponSupportedAttachments and GetWeaponSupportedAttachments(weaponName) or nil
    if not sup then return end

    local att = type(attachmentsMap) == 'table' and attachmentsMap or {}
    for slotId, compName in pairs(sup) do
        local compHash = joaat(compName)
        if att[slotId] then
            if not HasPedGotWeaponComponent(ped, wHash, compHash) then
                GiveWeaponComponentToPed(ped, wHash, compHash)
            end
        else
            if HasPedGotWeaponComponent(ped, wHash, compHash) then
                RemoveWeaponComponentFromPed(ped, wHash, compHash)
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(250)
        if activeWeaponName and InvClient.PlayerLoaded and not LocalPlayer.state['arcane:inCharCreator'] then
            local ped = PlayerPedId()
            local isDead = (InvClient.PlayerData and (InvClient.PlayerData.isDead or InvClient.PlayerData.isDowned))
                or LocalPlayer.state['arcane:isDead']

            if isDead or not playerStillOwnsWeapon(activeWeaponName) then
                flushPendingWeaponAmmo(activeWeaponName)
                RemoveWeaponFromPed(ped, joaat(activeWeaponName))
                SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
                activeWeaponName = nil
                activeWeaponSlot = nil
                activeWeaponAttachments = {}
            else
                local busyAnim = lib and lib.progressActive and lib.progressActive()
                if not busyAnim
                    and not IsPedInAnyVehicle(ped, true)
                    and not IsPedRagdoll(ped)
                    and not IsPedClimbing(ped)
                    and not IsPedFalling(ped)
                    and not IsPedSwimming(ped)
                then
                    local wHash = joaat(activeWeaponName)
                    if not HasPedGotWeapon(ped, wHash, false) then
                        local def = GetItemDefinition(activeWeaponName)
                        local expectedAmmo = (def and def.ammoItem)
                            and math.max(0, getClientAvailableAmmo(def.ammoItem) - pendingShotsFired)
                            or 0
                        GiveWeaponToPed(ped, wHash, expectedAmmo, false, true)
                        applyWeaponAttachmentsToPed(ped, activeWeaponName, activeWeaponAttachments)
                        SetCurrentPedWeapon(ped, wHash, true)
                    elseif GetSelectedPedWeapon(ped) ~= wHash then
                        SetCurrentPedWeapon(ped, wHash, true)
                    end
                    syncActiveWeaponAmmo()
                end
            end
        end
    end
end)

RegisterNetEvent('arcane_inventory:client:toggleWeapon', function(weaponName, ammoCount, slot, attachments)
    local ped = PlayerPedId()
    local wHash = joaat(weaponName)

    if activeWeaponName == weaponName then
        flushPendingWeaponAmmo(activeWeaponName)
        activeWeaponName = nil
        activeWeaponSlot = nil
        activeWeaponAttachments = {}
        SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
        RemoveWeaponFromPed(ped, wHash)
        notify('Arma rinfoderata.', 'inform', 2000)
    else
        if activeWeaponName then
            flushPendingWeaponAmmo(activeWeaponName)
        end
        pendingShotsFired = 0
        local initialAmmo = math.max(0, tonumber(ammoCount) or 0)
        local def = GetItemDefinition(weaponName)
        if def and def.ammoItem then
            InvClient.PlayerData.ammoTotals = InvClient.PlayerData.ammoTotals or {}
            InvClient.PlayerData.ammoTotals[def.ammoItem] = initialAmmo
        end

        activeWeaponAttachments = type(attachments) == 'table' and attachments or {}
        SetWeaponsNoAutoswap(true)
        SetPedCanSwitchWeapon(ped, false)
        SetPedConfigFlag(ped, 48, true)
        RemoveAllPedWeapons(ped, true)
        GiveWeaponToPed(ped, wHash, initialAmmo, false, true)
        applyWeaponAttachmentsToPed(ped, weaponName, activeWeaponAttachments)
        SetCurrentPedWeapon(ped, wHash, true)
        activeWeaponName = weaponName
        activeWeaponSlot = slot
        notify('Arma impugnata.', 'inform', 2000)
    end
end)

RegisterNetEvent('arcane_inventory:client:syncWeaponAttachments', function(weaponName, slot, attachments)
    if activeWeaponName and activeWeaponName == weaponName and (not activeWeaponSlot or not slot or tonumber(activeWeaponSlot) == tonumber(slot)) then
        activeWeaponAttachments = type(attachments) == 'table' and attachments or {}
        applyWeaponAttachmentsToPed(PlayerPedId(), activeWeaponName, activeWeaponAttachments)
        syncActiveWeaponAmmo()
    end
end)

RegisterNetEvent('arcane_inventory:client:useAmmoItem', function(ammoItemName, ammoTotals)
    if type(ammoTotals) == 'table' then
        InvClient.PlayerData.ammoTotals = ammoTotals
    end
    if not activeWeaponName then
        notify('Impugna prima un\'arma: le munizioni nello zaino vengono usate automaticamente.', 'inform', 2500)
        return
    end
    local def = GetItemDefinition(activeWeaponName)
    if not def or def.ammoItem ~= ammoItemName then
        notify('Queste munizioni non sono compatibili con l\'arma che hai in mano!', 'error', 2500)
        return
    end
    syncActiveWeaponAmmo()
    requestWeaponReload(true)
end)

RegisterNetEvent('arcane_inventory:client:disarmIfWeapon', function(weaponName)
    if activeWeaponName == weaponName then
        flushPendingWeaponAmmo(activeWeaponName)
        local ped = PlayerPedId()
        activeWeaponName = nil
        activeWeaponSlot = nil
        RemoveWeaponFromPed(ped, joaat(weaponName))
        SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
    end
end)

RegisterNetEvent('arcane_inventory:client:disarmAll', function()
    if activeWeaponName then
        flushPendingWeaponAmmo(activeWeaponName)
    end
    local ped = PlayerPedId()
    activeWeaponName = nil
    activeWeaponSlot = nil
    RemoveAllPedWeapons(ped, true)
    SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
end)

CreateThread(function()
    while true do
        Wait(1000)
        if pendingShotsFired > 0 and activeWeaponName then
            flushPendingWeaponAmmo(activeWeaponName)
        end
    end
end)

local function drawDropLabel3D(coords, text)
    local onScreen, sx, sy = World3dToScreen2d(coords.x, coords.y, coords.z)
    if not onScreen then return end
    SetTextScale(0.32, 0.32)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(251, 191, 36, 235)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(InvLocale.prompt(text))
    EndTextCommandDisplayText(sx, sy)
end

RegisterNetEvent('arcane_inventory:client:syncDrops', function(drops)
    worldDrops = drops or {}
    for id, entity in pairs(spawnedDropProps) do
        if not worldDrops[id] then
            if DoesEntityExist(entity) then DeleteObject(entity) end
            spawnedDropProps[id] = nil
        end
    end
end)

-- Keep a 5 m margin so movement cannot skip an entry crossing the render radius.
-- Include existing props once outside the radius for normal cleanup.
function InvClient.NewProximityFilter(radius, spawned)
    local origin, previous, nearby
    return function(entries, pos)
        if entries ~= previous or not origin or #(pos - origin) >= 5.0 then
            origin, previous, nearby = pos, entries, {}
            for id, entry in pairs(entries) do
                local c = entry.coords
                local point = vec3(c.x, c.y, c.z)
                if spawned[id] or #(point - pos) <= radius + 5.0 then
                    nearby[#nearby + 1] = { id = id, data = entry, pos = point }
                end
            end
        end
        return nearby
    end
end

CreateThread(function()
    local filter = InvClient.NewProximityFilter(35.0, spawnedDropProps)
    local textShown = false
    while true do
        local sleep = 1000
        if InvClient.PlayerLoaded then
            local ped = PlayerPedId()
            local pCoords = GetEntityCoords(ped)
            local nearAnyDrop = false

            for _, item in ipairs(filter(worldDrops, pCoords)) do
                local id, d, dVec = item.id, item.data, item.pos
                local dist = #(pCoords - dVec)

                if dist < 35.0 then
                    if not spawnedDropProps[id] or not DoesEntityExist(spawnedDropProps[id]) then
                        local model = InvConfig.DropProp or `prop_med_bag_01b`
                        lib.requestModel(model, 3000)
                        if worldDrops[id] ~= d then
                            SetModelAsNoLongerNeeded(model)
                            sleep = 0
                            break
                        end
                        local obj = CreateObject(model, dVec.x, dVec.y, dVec.z - 0.92, false, false, false)
                        PlaceObjectOnGroundProperly(obj)
                        FreezeEntityPosition(obj, true)
                        SetEntityCollision(obj, false, false)
                        spawnedDropProps[id] = obj
                        SetModelAsNoLongerNeeded(model)
                    end

                    if dist <= 12.0 then
                        sleep = 0
                        DrawMarker(25, dVec.x, dVec.y, dVec.z - 0.94, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.75, 0.75, 0.75, 245, 158, 11, 130, false, false, 2, false, nil, nil, false)
                        if dist <= 6.5 and not inventoryOpen then
                            drawDropLabel3D(vec3(dVec.x, dVec.y, dVec.z + 0.28), ('📦 %s'):format(d.label or 'Bottino a Terra'))
                        end
                    end

                    if dist <= (InvConfig.DropInteractDistance or 2.5)
                        and not (InvClient.PlayerData and (InvClient.PlayerData.isDead or InvClient.PlayerData.isDowned))
                        and not LocalPlayer.state['arcane:isDead']
                    then
                        sleep = 0
                        nearAnyDrop = true
                        DrawMarker(20, dVec.x, dVec.y, dVec.z + 0.05, 0.0, 0.0, 0.0, 0.0, 180.0, 0.0, 0.20, 0.20, 0.20, 251, 191, 36, 200, true, true, 2, false, nil, nil, false)
                    end
                elseif spawnedDropProps[id] then
                    if DoesEntityExist(spawnedDropProps[id]) then DeleteObject(spawnedDropProps[id]) end
                    spawnedDropProps[id] = nil
                end
            end

            if nearAnyDrop and not textShown and not InvClient.IsBusy() then
                textShown = true
                lib.showTextUI(InvLocale.text('[TAB] Ispeziona Bottino a Terra'))
            elseif textShown and (not nearAnyDrop or InvClient.IsBusy()) then
                textShown = false
                lib.hideTextUI()
            end
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(resName)
    if resName ~= GetCurrentResourceName() then return end
    if inventoryOpen then
        SetNuiFocus(false, false)
    end
    for _, obj in pairs(spawnedDropProps) do
        if DoesEntityExist(obj) then DeleteObject(obj) end
    end
end)

AddStateBagChangeHandler('arcane:isDead', ('player:%s'):format(GetPlayerServerId(PlayerId())), function(_, _, val)
    if val == true and inventoryOpen then
        InvClient.CloseInventory()
    end
end)

RegisterNUICallback('closeInventory', function(_, cb)
    InvClient.CloseInventory()
    cb({ ok = true })
end)

RegisterNUICallback('moveItem', function(data, cb)
    local result = lib.callback.await('arcane_inventory:moveItem', false, data)
    if result and result.player then
        mergeIncomingPlayerData(result.player)
        if syncActiveWeaponAmmo then syncActiveWeaponAmmo() end
    end
    if result and result.secondary then
        updateSecondaryTracking(result.secondary)
    end
    cb(result or { ok = false })
end)

RegisterNUICallback('takeAll', function(data, cb)
    local result = lib.callback.await('arcane_inventory:takeAll', false, data and data.containerId)
    if result and result.player then
        mergeIncomingPlayerData(result.player)
        if syncActiveWeaponAmmo then syncActiveWeaponAmmo() end
    end
    if result and result.secondary then
        updateSecondaryTracking(result.secondary)
    end
    cb(result or { ok = false })
end)

RegisterNUICallback('currencyAction', function(data, cb)
    local result = lib.callback.await('arcane_inventory:currencyAction', false, data)
    if result and result.player then
        mergeIncomingPlayerData(result.player)
    end
    if result and result.secondary then
        updateSecondaryTracking(result.secondary)
    end
    cb(result or { ok = false })
end)

RegisterNUICallback('useItem', function(data, cb)
    if data and data.slot ~= nil then
        local def = data.name and GetItemDefinition(data.name) or nil
        if def and def.close and not def.equipSlot then
            InvClient.CloseInventory()
        end
        TriggerServerEvent('arcane_inventory:server:useSlot', data.slot)
    end
    cb({ ok = true })
end)

RegisterNUICallback('rotatePreview', function(data, cb)
    if data and data.deltaX then
        InvClient.Equipment.RotatePreviewCamera(data.deltaX)
    end
    cb({ ok = true })
end)

RegisterNUICallback('setPreviewViewport', function(data, cb)
    if data then
        InvClient.Equipment.SetPreviewViewport(data.cx, data.cy, data.hr, data.enabled == true)
    end
    cb({ ok = true })
end)

RegisterNUICallback('upgradeSkill', function(data, cb)
    local res = lib.callback.await('arcane_inventory:upgradeSkill', false, data and data.skillId)
    cb(res or { ok = false })
end)

RegisterNUICallback('openBackpackStash', function(data, cb)
    local res = lib.callback.await('arcane_inventory:openBackpackStash', false, data)
    if res and res.secondary and data and data.replaceSecondary then
        updateSecondaryTracking(res.secondary)
    end
    cb(res or { ok = false })
end)

RegisterNUICallback('openKeyringStash', function(_, cb)
    local res = lib.callback.await('arcane_inventory:openKeyringStash', false)
    if res and res.player then
        mergeIncomingPlayerData(res.player)
    end
    cb(res or { ok = false })
end)

RegisterNUICallback('openAmmoPouchStash', function(data, cb)
    local res = lib.callback.await('arcane_inventory:openAmmoPouchStash', false, data)
    if res and res.player then
        mergeIncomingPlayerData(res.player)
        if syncActiveWeaponAmmo then syncActiveWeaponAmmo() end
    end
    cb(res or { ok = false })
end)

RegisterNUICallback('toggleEquippedRadio', function(_, cb)
    if GetResourceState('arcane_radio') == 'started' then
        TriggerServerEvent('arcane_radio:server:togglePortableRadio')
    else
        TriggerEvent('arcane_inventory:client:onRadioToggle')
        InvLocale.notify({ title = 'Radio', description = 'Ricetrasmittente portatile attiva.', type = 'inform' })
    end
    cb({ ok = true })
end)

local UI_LAYOUT_KVP_KEY = 'arcane_inv_ui_layout_v1'
local cachedClientUILayout = nil
local uiLayoutSyncSeq = 0

do
    local rawKvp = GetResourceKvpString(UI_LAYOUT_KVP_KEY)
    if rawKvp and rawKvp ~= '' then
        local ok, decoded = pcall(json.decode, rawKvp)
        if ok and type(decoded) == 'table' then
            cachedClientUILayout = decoded
        end
    end
end

local function writeClientLayoutKvp(layoutTbl)
    if type(layoutTbl) ~= 'table' then return end
    local ok, encoded = pcall(json.encode, layoutTbl)
    if ok and encoded then
        SetResourceKvp(UI_LAYOUT_KVP_KEY, encoded)
    end
end

local function scheduleServerLayoutSync(delayMs)
    uiLayoutSyncSeq = uiLayoutSyncSeq + 1
    local mySeq = uiLayoutSyncSeq
    CreateThread(function()
        if delayMs and delayMs > 0 then
            Wait(delayMs)
        end
        if mySeq ~= uiLayoutSyncSeq then return end
        if type(cachedClientUILayout) == 'table' then
            TriggerServerEvent('arcane_inventory:server:saveUILayout', cachedClientUILayout)
        end
    end)
end

function InvClient.ResolveMergedUILayout(serverLayout)
    if type(serverLayout) == 'table' and type(cachedClientUILayout) == 'table' then
        local srvTs = tonumber(serverLayout.updatedAt) or 0
        local cliTs = tonumber(cachedClientUILayout.updatedAt) or 0
        local srvRev = tonumber(serverLayout.rev) or 0
        local cliRev = tonumber(cachedClientUILayout.rev) or 0
        if srvTs > cliTs or (srvTs == cliTs and srvRev >= cliRev) then
            cachedClientUILayout = serverLayout
            writeClientLayoutKvp(serverLayout)
        else
            scheduleServerLayoutSync(250)
        end
    elseif type(serverLayout) == 'table' then
        cachedClientUILayout = serverLayout
        writeClientLayoutKvp(serverLayout)
    elseif type(cachedClientUILayout) == 'table' then
        scheduleServerLayoutSync(500)
    end
    return cachedClientUILayout
end

RegisterNUICallback('saveUILayout', function(data, cb)
    if type(data) == 'table' and type(data.layout) == 'table' then
        cachedClientUILayout = data.layout
        writeClientLayoutKvp(cachedClientUILayout)
        if data.immediate then
            uiLayoutSyncSeq = uiLayoutSyncSeq + 1
            TriggerServerEvent('arcane_inventory:server:saveUILayout', cachedClientUILayout)
        else
            scheduleServerLayoutSync(650)
        end
    end
    cb({ ok = true })
end)

RegisterNUICallback('toggleItemLock', function(data, cb)
    local result = lib.callback.await('arcane_inventory:toggleItemLock', false, data)
    if result and result.player then
        mergeIncomingPlayerData(result.player)
    end
    if result and result.secondary then
        updateSecondaryTracking(result.secondary)
    end
    cb(result or { ok = false })
end)

RegisterNUICallback('sortContainer', function(data, cb)
    local result = lib.callback.await('arcane_inventory:sortContainer', false, data)
    if result and result.player then
        mergeIncomingPlayerData(result.player)
    end
    if result and result.secondary then
        updateSecondaryTracking(result.secondary)
    end
    cb(result or { ok = false })
end)

RegisterNUICallback('dropToGround', function(data, cb)
    local result = lib.callback.await('arcane_inventory:dropToGround', false, data)
    if result and result.player then
        mergeIncomingPlayerData(result.player)
        if syncActiveWeaponAmmo then syncActiveWeaponAmmo() end
    end
    if result and result.secondary then
        updateSecondaryTracking(result.secondary)
    end
    cb(result or { ok = false })
end)

RegisterNUICallback('dismantleItem', function(data, cb)
    local result = lib.callback.await('arcane_inventory:dismantleItem', false, data)
    if result and result.player then
        mergeIncomingPlayerData(result.player)
        if syncActiveWeaponAmmo then syncActiveWeaponAmmo() end
    end
    if result and result.secondary then
        updateSecondaryTracking(result.secondary)
    end
    cb(result or { ok = false })
end)

RegisterNUICallback('repairItem', function(data, cb)
    local result = lib.callback.await('arcane_inventory:repairItem', false, data)
    if result and result.player then
        mergeIncomingPlayerData(result.player)
        if InvClient.Equipment and InvClient.Equipment.OnPlayerDataSynced then
            InvClient.Equipment.OnPlayerDataSynced(InvClient.PlayerData, false)
        end
        if syncActiveWeaponAmmo then syncActiveWeaponAmmo() end
    end
    if result and result.secondary then
        updateSecondaryTracking(result.secondary)
    end
    cb(result or { ok = false })
end)

RegisterNUICallback('setWeaponAttachment', function(data, cb)
    local result = lib.callback.await('arcane_inventory:setWeaponAttachment', false, data)
    if result and result.player then
        mergeIncomingPlayerData(result.player)
        if syncActiveWeaponAmmo then syncActiveWeaponAmmo() end
    end
    if result and result.secondary then
        updateSecondaryTracking(result.secondary)
    end
    if result and result.ok and result.weaponItem and InvClient.Studio and InvClient.Studio.UpdateAttachments then
        local attMap = result.weaponItem.metadata and result.weaponItem.metadata.attachments or {}
        InvClient.Studio.UpdateAttachments(attMap)
    end
    cb(result or { ok = false })
end)

RegisterNUICallback('openInspect3D', function(data, cb)
    if not inventoryOpen then cb({ ok = false }) return end
    InvClient.Equipment.SetPreviewStudio(true)
    local success, ok = pcall(InvClient.Studio.Open, data and data.item)
    if not success or not ok or not inventoryOpen then
        InvClient.Studio.Close()
        if not success then
            ClearFocus()
            ClearHdArea()
            print('[arcane_inventory] Studio: ' .. tostring(ok))
        end
        InvClient.Equipment.SetPreviewStudio(false)
        ok = false
    end
    cb({ ok = ok })
end)

RegisterNUICallback('rotateInspect3D', function(data, cb)
    if InvClient.Studio and InvClient.Studio.Rotate and data then
        InvClient.Studio.Rotate(data.deltaX, data.deltaY)
    end
    cb({ ok = true })
end)

RegisterNUICallback('zoomInspect3D', function(data, cb)
    if InvClient.Studio and InvClient.Studio.Zoom and data then
        InvClient.Studio.Zoom(data.delta)
    end
    cb({ ok = true })
end)

RegisterNUICallback('resetInspect3D', function(_, cb)
    if InvClient.Studio and InvClient.Studio.ResetView then
        InvClient.Studio.ResetView()
    end
    cb({ ok = true })
end)

RegisterNUICallback('closeInspect3D', function(_, cb)
    if InvClient.Studio and InvClient.Studio.Close then
        InvClient.Studio.Close()
    end
    InvClient.Equipment.SetPreviewStudio(false)
    cb({ ok = true })
end)

RegisterNetEvent('arcane_inventory:client:openStash', function(stashId, forceReplace)
    if inventoryOpen then
        if not forceReplace then
            return
        end
        InvClient.CloseInventory()
        Wait(80)
    end
    InvClient.OpenInventory(stashId, nil, { forceReplace = (forceReplace == true), allowWhileBusy = true })
end)

exports('OpenInventory', function() return InvClient.OpenInventory() end)
exports('OpenPersonalInventory', function() return InvClient.OpenInventory('__personal__') end)
exports('CloseInventory', function() InvClient.CloseInventory() end)
exports('OpenStash', function(stashId) return InvClient.OpenInventory(stashId) end)
exports('OpenVehicleTrunk', function(plate, vehClass)
    return InvClient.OpenInventory(nil, {
        kind = 'trunk',
        plate = plate,
        vehClass = vehClass
    })
end)
exports('IsInventoryOpen', function() return inventoryOpen end)
exports('IsInventoryBusy', function() return InvClient.IsBusy() end)
exports('SetExternalInventoryBusy', function(active, maxDurationMs)
    InvClient.SetExternalBusy(active, maxDurationMs)
end)
exports('GetActiveWeaponName', function() return activeWeaponName end)
exports('HasKeyInKeyring', function(plate)
    if not plate then return false end
    local norm = tostring(plate):gsub('%s+', ''):upper()
    if norm == '' then return false end
    local kr = InvClient.PlayerData and InvClient.PlayerData.keyring
    if kr and type(kr.plates) == 'table' and kr.plates[norm] == true then
        return true
    end
    local eq = InvClient.PlayerData and InvClient.PlayerData.equipment
    if type(eq) == 'table' then
        for _, it in pairs(eq) do
            if type(it) == 'table' and it.name == 'vehicle_key' and it.metadata and it.metadata.plate then
                if tostring(it.metadata.plate):gsub('%s+', ''):upper() == norm then
                    return true
                end
            end
        end
    end
    return false
end)
