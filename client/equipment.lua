local AttachedVisualProps = {}
local lastAppliedEquipHash = ''
local lastAppliedArmorSig = ''

local ArmorTracking = {
    initialized = false,
    lastObservedPedArmor = 0,
    lastSyncedGearArmor = 0,
    adminBonusArmor = 0,
    pendingGearArmorLoss = 0,
    inFlightGearArmorLoss = 0,
    flushing = false,
    helmetCritProtected = nil
}

local ArmoredWardrobeSlots = { 'head', 'face', 'body', 'back', 'hands', 'legs', 'feet' }

local function getSlotDurability(itemRef)
    if type(itemRef) == 'table' then
        if type(itemRef.metadata) == 'table' and itemRef.metadata.durability ~= nil then
            return math.max(0, math.min(100, tonumber(itemRef.metadata.durability) or 0))
        end
        return 100
    end
    return itemRef and 100 or 0
end

local function computeEffectiveSlotArmor(itemRef)
    if not itemRef then return 0, 0, nil end
    local iName = type(itemRef) == 'table' and itemRef.name or itemRef
    local def = iName and GetItemDefinition(iName) or nil
    local bonus = tonumber(def and def.armorBonus) or 0
    local dur = getSlotDurability(itemRef)
    if bonus <= 0 or dur <= 0 then
        return 0, dur, def
    end
    local eff = math.max(1, math.floor((bonus * (dur / 100.0)) + 0.5))
    return eff, dur, def
end

function InvClient.Equipment.ComputeEffectiveGearArmor(equipMap)
    equipMap = equipMap or (InvClient.PlayerData and InvClient.PlayerData.equipment) or {}
    local total = 0
    local sigParts = {}
    local hasIntactHelmet = false

    for _, slotKeyName in ipairs(ArmoredWardrobeSlots) do
        local itemRef = equipMap[slotKeyName]
        if itemRef then
            local eff, dur, def = computeEffectiveSlotArmor(itemRef)
            total = total + eff
            if slotKeyName == 'head' and eff > 0 and dur > 0 then
                hasIntactHelmet = true
            end
            if def and (tonumber(def.armorBonus) or 0) > 0 then
                sigParts[#sigParts + 1] = ('%s:%s:%d'):format(slotKeyName, def.name, math.floor(dur))
            end
        end
    end

    return math.min(100, total), hasIntactHelmet, table.concat(sigParts, '|')
end

function InvClient.Equipment.HasIntactArmorInSlot(slotName)
    local eq = InvClient.PlayerData and InvClient.PlayerData.equipment
    if type(eq) ~= 'table' or not slotName then return false end
    local eff, dur = computeEffectiveSlotArmor(eq[tostring(slotName)])
    return eff > 0 and dur > 0
end

local function applyHelmetCriticalHitState(ped, hasIntactHelmet)
    if not ped or ped <= 0 or not DoesEntityExist(ped) then return end
    local protectCrit = (hasIntactHelmet == true)
    if ArmorTracking.helmetCritProtected ~= protectCrit then
        ArmorTracking.helmetCritProtected = protectCrit
    end
    SetPedSuffersCriticalHits(ped, not protectCrit)
end

local function syncPedArmorToEquippedDurability(ped, equipMap, forceApply)
    if not ped or ped <= 0 or not DoesEntityExist(ped) or ped ~= PlayerPedId() then return end
    local gearArmor, hasIntactHelmet, armorSig = InvClient.Equipment.ComputeEffectiveGearArmor(equipMap)
    applyHelmetCriticalHitState(ped, hasIntactHelmet)

    ArmorTracking.lastSyncedGearArmor = gearArmor
    local unconfirmedLoss = ArmorTracking.pendingGearArmorLoss + ArmorTracking.inFlightGearArmorLoss
    local expectedGearNow = math.max(0, gearArmor - unconfirmedLoss)
    local targetPedArmor = math.min(100, expectedGearNow + ArmorTracking.adminBonusArmor)

    if forceApply or not ArmorTracking.initialized or armorSig ~= lastAppliedArmorSig then
        lastAppliedArmorSig = armorSig
        ArmorTracking.initialized = true
        if GetPedArmour(ped) ~= targetPedArmor then
            SetPedArmour(ped, targetPedArmor)
        end
        ArmorTracking.lastObservedPedArmor = targetPedArmor
    end
end

function InvClient.Equipment.FlushPendingArmorDamage(syncWait)
    if ArmorTracking.flushing or ArmorTracking.pendingGearArmorLoss <= 0 then return end
    if not InvClient.PlayerLoaded then return end

    local toFlush = ArmorTracking.pendingGearArmorLoss
    ArmorTracking.pendingGearArmorLoss = 0
    ArmorTracking.inFlightGearArmorLoss = ArmorTracking.inFlightGearArmorLoss + toFlush
    ArmorTracking.flushing = true

    local function doFlush()
        local ok, res = pcall(function()
            return lib.callback.await('arcane_inventory:degradeEquippedArmor', false, toFlush)
        end)
        ArmorTracking.inFlightGearArmorLoss = math.max(0, ArmorTracking.inFlightGearArmorLoss - toFlush)
        ArmorTracking.flushing = false

        if ok and type(res) == 'table' and res.ok and res.player then
            if InvClient.ApplyServerPlayerSync then
                InvClient.ApplyServerPlayerSync(res.player)
            else
                InvClient.PlayerData = res.player
            end
            SendNUIMessage({ action = 'syncPlayerData', player = InvClient.PlayerData })
            syncPedArmorToEquippedDurability(PlayerPedId(), InvClient.PlayerData.equipment, true)
        end
    end

    if syncWait == true then
        doFlush()
    else
        CreateThread(doFlush)
    end
end

AddEventHandler('arcane_admin:client:setArmor', function(amount)
    local target = math.max(0, math.min(100, math.floor(tonumber(amount) or 100)))
    local unconfirmedLoss = ArmorTracking.pendingGearArmorLoss + ArmorTracking.inFlightGearArmorLoss
    local activeGear = math.max(0, ArmorTracking.lastSyncedGearArmor - unconfirmedLoss)
    ArmorTracking.adminBonusArmor = math.max(0, target - activeGear)
    ArmorTracking.lastObservedPedArmor = target
end)

local WeaponAttachments = {
    ['holster_hip'] = {
        bone = 11816,
        pos = vec3(-0.04, 0.02, -0.21),
        rot = vec3(-85.0, 0.0, 0.0)
    },
    ['belt_left'] = {
        bone = 11816,
        pos = vec3(-0.04, -0.06, 0.19),
        rot = vec3(95.0, 0.0, 0.0)
    },
    ['belt_front'] = {
        bone = 11816,
        pos = vec3(0.08, 0.14, 0.14),
        rot = vec3(0.0, 90.0, 0.0)
    },
    ['back_primary'] = {
        bone = 24818,
        pos = vec3(0.08, -0.15, 0.02),
        posWithBag = vec3(0.08, -0.25, 0.02),
        rot = vec3(0.0, 155.0, 0.0)
    },
    ['back_secondary'] = {
        bone = 24818,
        pos = vec3(-0.06, -0.16, -0.06),
        posWithBag = vec3(-0.06, -0.26, -0.06),
        rot = vec3(0.0, 28.0, 0.0)
    }
}

local function isFemalePed(ped)
    return GetEntityModel(ped) == `mp_f_freemode_01`
end

local function isFreemodePed(ped)
    local m = GetEntityModel(ped)
    return m == `mp_m_freemode_01` or m == `mp_f_freemode_01`
end

function InvClient.Equipment.ApplyWornClothing(ped, equipMap)
    if not ped or ped <= 0 or not DoesEntityExist(ped) then return end
    equipMap = equipMap or {}

    local hashParts = {}
    for _, k in ipairs({ 'head', 'face', 'body', 'back', 'hands', 'legs', 'feet' }) do
        local v = equipMap[k]
        hashParts[#hashParts + 1] = k .. ':' .. tostring(type(v) == 'table' and v.name or v or 'none')
    end
    local newHash = tostring(ped) .. '|' .. table.concat(hashParts, ';')
    if newHash == lastAppliedEquipHash then
        if ped == PlayerPedId() then
            syncPedArmorToEquippedDurability(ped, equipMap, false)
        end
        return
    end
    lastAppliedEquipHash = newHash
    ArmorTracking.helmetCritProtected = nil

    if not isFreemodePed(ped) then return end
    local female = isFemalePed(ped)

    local headName = type(equipMap.head) == 'table' and equipMap.head.name or equipMap.head
    local headDef = headName and GetItemDefinition(headName) or nil
    if headDef and headDef.clothing and headDef.clothing.isProp then
        local c = female and headDef.clothing.female or headDef.clothing.male
        SetPedPropIndex(ped, headDef.clothing.propIndex or 0, c.drawable, c.texture or 0, true)
    else
        ClearPedProp(ped, 0)
    end

    local faceName = type(equipMap.face) == 'table' and equipMap.face.name or equipMap.face
    local faceDef = faceName and GetItemDefinition(faceName) or nil
    if faceDef and faceDef.clothing then
        local c = female and faceDef.clothing.female or faceDef.clothing.male
        SetPedComponentVariation(ped, 1, c.drawable, c.texture or 0, 2)
    else
        SetPedComponentVariation(ped, 1, 0, 0, 2)
    end

    local bodyName = type(equipMap.body) == 'table' and equipMap.body.name or equipMap.body
    local bodyDef = bodyName and GetItemDefinition(bodyName) or nil
    local defaultArms = female and 2 or 0
    if bodyDef and bodyDef.clothing then
        local c = female and bodyDef.clothing.female or bodyDef.clothing.male
        SetPedComponentVariation(ped, 11, c.drawable, c.texture or 0, 2)
        SetPedComponentVariation(ped, 8, c.undershirt or 15, 0, 2)
        SetPedComponentVariation(ped, 9, c.bproof or 0, 0, 2)
        defaultArms = c.arms or 15
    else
        SetPedComponentVariation(ped, 11, female and 2 or 0, 2, 2)
        SetPedComponentVariation(ped, 8, 15, 0, 2)
        SetPedComponentVariation(ped, 9, 0, 0, 2)
    end

    local handsName = type(equipMap.hands) == 'table' and equipMap.hands.name or equipMap.hands
    local handsDef = handsName and GetItemDefinition(handsName) or nil
    if handsDef and handsDef.clothing then
        local c = female and handsDef.clothing.female or handsDef.clothing.male
        SetPedComponentVariation(ped, 3, c.drawable, c.texture or 0, 2)
    else
        SetPedComponentVariation(ped, 3, defaultArms, 0, 2)
    end

    local backName = type(equipMap.back) == 'table' and equipMap.back.name or equipMap.back
    local backDef = backName and GetItemDefinition(backName) or nil
    if backDef and backDef.clothing then
        local c = female and backDef.clothing.female or backDef.clothing.male
        SetPedComponentVariation(ped, 5, c.drawable, c.texture or 0, 2)
    else
        SetPedComponentVariation(ped, 5, 0, 0, 2)
    end

    local legsName = type(equipMap.legs) == 'table' and equipMap.legs.name or equipMap.legs
    local legsDef = legsName and GetItemDefinition(legsName) or nil
    if legsDef and legsDef.clothing then
        local c = female and legsDef.clothing.female or legsDef.clothing.male
        SetPedComponentVariation(ped, 4, c.drawable, c.texture or 0, 2)
    else
        SetPedComponentVariation(ped, 4, 14, 0, 2)
    end

    local feetName = type(equipMap.feet) == 'table' and equipMap.feet.name or equipMap.feet
    local feetDef = feetName and GetItemDefinition(feetName) or nil
    if feetDef and feetDef.clothing then
        local c = female and feetDef.clothing.female or feetDef.clothing.male
        SetPedComponentVariation(ped, 6, c.drawable, c.texture or 0, 2)
    else
        SetPedComponentVariation(ped, 6, 1, 0, 2)
    end

    if ped == PlayerPedId() then
        syncPedArmorToEquippedDurability(ped, equipMap, true)

        local activeWepHash = InvClient.GetActiveWeaponHash and InvClient.GetActiveWeaponHash() or nil
        if activeWepHash and HasPedGotWeapon(ped, activeWepHash, false) and not IsPedInAnyVehicle(ped, false) then
            SetCurrentPedWeapon(ped, activeWepHash, true)
        end
    end
end

local function clearPropsForServerId(srvId)
    local map = AttachedVisualProps[srvId]
    if not map then return end
    for _, ent in pairs(map) do
        if DoesEntityExist(ent) then DeleteObject(ent) end
    end
    AttachedVisualProps[srvId] = nil
end

local function syncPlayerVisualProps(srvId, ped, visualGear, previewProps, isCurrent)
    if not ped or ped <= 0 or not DoesEntityExist(ped) then
        if not previewProps then clearPropsForServerId(srvId) end
        return
    end

    local desired = {}
    local equip = (visualGear and visualGear.equipment) or {}
    local weapons = (visualGear and visualGear.weapons) or {}
    local hasBackpack = equip.back ~= nil
    local selectedWeaponHash = GetSelectedPedWeapon(ped)
    local activeLocalHash = (ped == PlayerPedId() and InvClient.GetActiveWeaponHash) and InvClient.GetActiveWeaponHash() or nil

    if hasBackpack and not isFreemodePed(ped) then
        local bDef = GetItemDefinition(equip.back)
        local bagModel = (bDef and bDef.clothing and bDef.clothing.propModel) or 'p_michael_backpack_s'
        desired['worn_bag'] = {
            model = bagModel,
            bone = 24818,
            pos = vec3(0.07, -0.11, 0.0),
            rot = vec3(0.0, 90.0, 0.0)
        }
    end

    local usedVisualSlots = {}
    for _, wName in ipairs(weapons) do
        local wHash = joaat(wName)
        local isHeldLocal = activeLocalHash and wHash == activeLocalHash and not IsPedInAnyVehicle(ped, false)
        if wHash ~= selectedWeaponHash and not isHeldLocal then
            local def = GetItemDefinition(wName)
            if def and def.visualModel then
                local vSlot = def.visualSlot or 'back_primary'
                if vSlot == 'back_primary' and usedVisualSlots['back_primary'] then
                    vSlot = 'back_secondary'
                end
                if not usedVisualSlots[vSlot] and WeaponAttachments[vSlot] then
                    usedVisualSlots[vSlot] = true
                    local att = WeaponAttachments[vSlot]
                    local offsetPos = (hasBackpack and att.posWithBag) and att.posWithBag or att.pos
                    desired[vSlot .. ':' .. wName] = {
                        model = def.visualModel,
                        bone = att.bone,
                        pos = offsetPos,
                        rot = att.rot
                    }
                end
            end
        end
    end

    local current = previewProps or AttachedVisualProps[srvId] or {}
    if not previewProps then AttachedVisualProps[srvId] = current end

    for k, ent in pairs(current) do
        if not desired[k] or not DoesEntityExist(ent) or GetEntityAttachedTo(ent) ~= ped then
            if DoesEntityExist(ent) then DeleteObject(ent) end
            current[k] = nil
        end
    end

    for k, spec in pairs(desired) do
        if not current[k] then
            local mHash = joaat(spec.model)
            if IsModelInCdimage(mHash) then
                lib.requestModel(mHash, 2500)
                if (isCurrent and not isCurrent()) or not DoesEntityExist(ped) then
                    SetModelAsNoLongerNeeded(mHash)
                    return
                end
                local pCoords = GetEntityCoords(ped)
                local obj = CreateObject(mHash, pCoords.x, pCoords.y, pCoords.z, false, false, false)
                SetEntityCollision(obj, false, false)
                SetEntityCompletelyDisableCollision(obj, false, true)
                AttachEntityToEntity(
                    obj,
                    ped,
                    GetPedBoneIndex(ped, spec.bone),
                    spec.pos.x, spec.pos.y, spec.pos.z,
                    spec.rot.x, spec.rot.y, spec.rot.z,
                    true, true, false, false, 2, true
                )
                SetModelAsNoLongerNeeded(mHash)
                current[k] = obj
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(450)
        if InvClient.PlayerLoaded then
            local myPed = PlayerPedId()
            local mySrvId = GetPlayerServerId(PlayerId())

            if not LocalPlayer.state['arcane:inCharCreator'] and InvClient.PlayerData and InvClient.PlayerData.equipment then
                InvClient.Equipment.ApplyWornClothing(myPed, InvClient.PlayerData.equipment)
            end

            local myGear = LocalPlayer.state['arcane:visualGear']
            syncPlayerVisualProps(mySrvId, myPed, myGear)

            local activePlayers = GetActivePlayers()
            local seenIds = { [mySrvId] = true }
            local myCoords = GetEntityCoords(myPed)

            for _, plyIdx in ipairs(activePlayers) do
                if plyIdx ~= PlayerId() then
                    local targetPed = GetPlayerPed(plyIdx)
                    local srvId = GetPlayerServerId(plyIdx)
                    seenIds[srvId] = true

                    if targetPed and targetPed > 0 and DoesEntityExist(targetPed) and #(myCoords - GetEntityCoords(targetPed)) < 45.0 then
                        local tGear = Player(srvId).state['arcane:visualGear']
                        syncPlayerVisualProps(srvId, targetPed, tGear)
                    else
                        clearPropsForServerId(srvId)
                    end
                end
            end

            for srvId in pairs(AttachedVisualProps) do
                if not seenIds[srvId] then
                    clearPropsForServerId(srvId)
                end
            end
        end
    end
end)

function InvClient.Equipment.SyncPreviewProps(ped, gear, props, isCurrent)
    syncPlayerVisualProps(nil, ped, gear, props, isCurrent)
end

local function handleEquipRefresh(pData)
    if LocalPlayer.state['arcane:inCharCreator'] then return end
    if pData and pData.equipment then
        InvClient.Equipment.ApplyWornClothing(PlayerPedId(), pData.equipment)
    end
    InvClient.Equipment.RefreshPreviewPed()
end

function InvClient.Equipment.OnPlayerDataSynced(pData, resetHash)
    if resetHash then
        lastAppliedEquipHash = ''
    end
    handleEquipRefresh(pData)
end

AddEventHandler('arcane:client:appearanceApplied', function()
    lastAppliedEquipHash = ''
    InvClient.Equipment.RefreshPreviewPed()
    if not LocalPlayer.state['arcane:inCharCreator'] and InvClient.PlayerData and InvClient.PlayerData.equipment then
        InvClient.Equipment.ApplyWornClothing(PlayerPedId(), InvClient.PlayerData.equipment)
    end
end)

AddEventHandler('onResourceStop', function(resName)
    if resName ~= GetCurrentResourceName() then return end
    InvClient.Equipment.StopPreviewCamera()
    for srvId in pairs(AttachedVisualProps) do
        clearPropsForServerId(srvId)
    end
end)

CreateThread(function()
    local lastFlushMs = 0
    while true do
        Wait(250)
        if InvClient.PlayerLoaded and not LocalPlayer.state['arcane:inCharCreator'] then
            local ped = PlayerPedId()
            if ped and ped > 0 and DoesEntityExist(ped) and not IsEntityDead(ped) then
                if not ArmorTracking.initialized and InvClient.PlayerData and InvClient.PlayerData.equipment then
                    syncPedArmorToEquippedDurability(ped, InvClient.PlayerData.equipment, true)
                end

                local curPedArmor = math.max(0, math.min(100, GetPedArmour(ped)))
                local prevObs = ArmorTracking.lastObservedPedArmor

                if curPedArmor < prevObs then
                    local lost = prevObs - curPedArmor
                    local adminUsed = math.min(ArmorTracking.adminBonusArmor, lost)
                    ArmorTracking.adminBonusArmor = ArmorTracking.adminBonusArmor - adminUsed
                    local gearLost = lost - adminUsed
                    if gearLost > 0 and ArmorTracking.lastSyncedGearArmor > 0 then
                        ArmorTracking.pendingGearArmorLoss = ArmorTracking.pendingGearArmorLoss + gearLost
                    end
                    ArmorTracking.lastObservedPedArmor = curPedArmor
                elseif curPedArmor > prevObs then
                    local unconfirmed = ArmorTracking.pendingGearArmorLoss + ArmorTracking.inFlightGearArmorLoss
                    local expectedMax = math.min(100, math.max(0, ArmorTracking.lastSyncedGearArmor - unconfirmed) + ArmorTracking.adminBonusArmor)
                    if curPedArmor > expectedMax then
                        if LocalPlayer.state['arcane:adminGod'] == true or LocalPlayer.state['arcane:staffDuty'] == true then
                            ArmorTracking.adminBonusArmor = curPedArmor - math.max(0, ArmorTracking.lastSyncedGearArmor - unconfirmed)
                            ArmorTracking.lastObservedPedArmor = curPedArmor
                        else
                            SetPedArmour(ped, expectedMax)
                            ArmorTracking.lastObservedPedArmor = expectedMax
                        end
                    else
                        ArmorTracking.lastObservedPedArmor = curPedArmor
                    end
                end

                local now = GetGameTimer()
                if ArmorTracking.pendingGearArmorLoss > 0 and (now - lastFlushMs) >= 850 then
                    lastFlushMs = now
                    InvClient.Equipment.FlushPendingArmorDamage(false)
                end
            end
        end
    end
end)

exports('ApplyWornClothing', function(ped, equipMap)
    InvClient.Equipment.ApplyWornClothing(ped, equipMap)
end)

exports('HasIntactArmorInSlot', function(slotName)
    return InvClient.Equipment.HasIntactArmorInSlot(slotName)
end)

exports('GetEffectiveEquippedArmor', function()
    local eff = InvClient.Equipment.ComputeEffectiveGearArmor(InvClient.PlayerData and InvClient.PlayerData.equipment)
    return eff
end)
