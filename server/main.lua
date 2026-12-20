local Core = InvServer.Core

local function sanitizeUILayoutPayload(raw)
    if type(raw) ~= 'table' then return nil end
    local allowedPanels = { topbar = true, secondary = true, backpack = true, equipment = true, skills = true }
    local allowedThemes = { default = true, tactical = true, glass = true, wasteland = true,
        crystal = true, journal = true, tacticalpro = true }
    local function validPanel(key)
        if allowedPanels[key] then return true end
        if type(key) ~= 'string' then return false end
        local theme, panel = key:match('^(%a+):(%a+)$')
        return (theme == 'crystal' or theme == 'journal' or theme == 'tacticalpro') and allowedPanels[panel] == true
    end
    local cleanTheme = (type(raw.theme) == 'string' and allowedThemes[raw.theme]) and raw.theme or nil
    local panels = {}
    if type(raw.panels) == 'table' then
        for k, v in pairs(raw.panels) do
            if validPanel(k) and type(v) == 'table' then
                local dx = tonumber(v.dxPct) or 0.0
                local dy = tonumber(v.dyPct) or 0.0
                panels[k] = {
                    dxPct = math.max(-1.0, math.min(1.0, dx)),
                    dyPct = math.max(-1.0, math.min(1.0, dy))
                }
            end
        end
    end

    local floatWins = {}
    if type(raw.floatWins) == 'table' then
        local count = 0
        for k, v in pairs(raw.floatWins) do
            if count >= 30 then break end
            if type(k) == 'string' and #k <= 64 and type(v) == 'table' then
                local xp = tonumber(v.xPct)
                local yp = tonumber(v.yPct)
                local px = tonumber(v.x)
                local py = tonumber(v.y)
                if (xp and yp) or (px and py) then
                    floatWins[k] = {
                        xPct = xp and math.max(0.0, math.min(1.0, xp)) or nil,
                        yPct = yp and math.max(0.0, math.min(1.0, yp)) or nil,
                        x = px and math.floor(px) or nil,
                        y = py and math.floor(py) or nil
                    }
                    count = count + 1
                end
            end
        end
    end

    return {
        version = 1,
        rev = math.max(0, math.floor(tonumber(raw.rev) or 0)),
        updatedAt = math.floor(tonumber(raw.updatedAt) or (os.time() * 1000)),
        locked = raw.locked == true,
        theme = cleanTheme,
        panels = panels,
        floatWins = floatWins
    }
end

function InvServer.EnsurePlayerUILayoutLoaded(src, pState, snap)
    if not pState then return nil end
    local info = (not snap or not snap.identifier) and Core:GetPlayerInfo(src) or nil
    local ident = (snap and snap.identifier) or (info and info.identifier) or pState.identifier or nil
    if not ident or ident == '' then return pState.uiLayout end
    if pState.uiLayoutLoaded and pState.uiLayoutIdent == ident then
        return pState.uiLayout
    end
    pState.uiLayoutIdent = ident
    pState.uiLayoutLoaded = true
    pState.uiLayout = InvDB.LoadUILayout and InvDB.LoadUILayout(ident) or nil
    return pState.uiLayout
end

local ActiveUILayoutSaveWorker = {}
local PendingUILayoutSave = {}

RegisterNetEvent('arcane_inventory:server:saveUILayout', function(rawLayout)
    local src = source
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return end

    local clean = sanitizeUILayoutPayload(rawLayout)
    if not clean then return end

    local info = Core:GetPlayerInfo(src)
    local snap = (not info or not info.identifier) and Core:GetSurvivorSnapshot(src) or nil
    local ident = (info and info.identifier) or (snap and snap.identifier) or pState.identifier or pState.uiLayoutIdent
    pState.uiLayout = clean
    pState.uiLayoutLoaded = true
    if ident and ident ~= '' then
        pState.uiLayoutIdent = ident
        PendingUILayoutSave[src] = { ident = ident, layout = clean }
        if ActiveUILayoutSaveWorker[src] then
            return
        end
        ActiveUILayoutSaveWorker[src] = true
        CreateThread(function()
            while PendingUILayoutSave[src] do
                Wait(450)
                local job = PendingUILayoutSave[src]
                PendingUILayoutSave[src] = nil
                if job and InvDB.SaveUILayout then
                    InvDB.SaveUILayout(job.ident, job.layout)
                end
            end
            ActiveUILayoutSaveWorker[src] = nil
        end)
    end
end)

local function loadPlayerSessionIntoInventory(src, survivorData, syncDropsNow)
    src = tonumber(src)
    if not src then return end
    InvPlayers[src] = {
        source = src,
        identifier = survivorData and survivorData.identifier or nil,
        inventory = InvServer.SanitizeItems(survivorData and survivorData.inventory, InvServer.GetBaseMaxSlots()),
        equipment = InvServer.SanitizeEquipment(survivorData and survivorData.equipment)
    }
    InvServer.SyncToCoreAndClient(src)
    if syncDropsNow ~= false then
        TriggerClientEvent('arcane_inventory:client:syncDrops', src, GetPublicDrops())
    end
end

if InvBridge then
    InvBridge.OnPlayerLoadedCallback = function(src, snap)
        loadPlayerSessionIntoInventory(src, snap, true)
    end
    InvBridge.OnPlayerUnloadedCallback = function(src)
        InvPlayers[tonumber(src) or 0] = nil
    end
end

CreateThread(function()
    Wait(InvBridge and 350 or 250)
    local ok, allLoaded = pcall(function()
        return Core:GetAllLoadedSurvivorsRaw()
    end)
    if ok and type(allLoaded) == 'table' then
        for src, snap in pairs(allLoaded) do
            local numSrc = tonumber(src)
            if numSrc then
                loadPlayerSessionIntoInventory(numSrc, snap, true)
            end
        end
    end
end)

AddEventHandler('arcane:server:playerLoaded', function(src, survivorData)
    loadPlayerSessionIntoInventory(src, survivorData, true)
end)

AddEventHandler('arcane:server:characterCreated', function(src, survivorData)
    loadPlayerSessionIntoInventory(src, survivorData, false)
end)

AddEventHandler('arcane:server:playerDropped', function(src)
    InvPlayers[tonumber(src) or 0] = nil
end)

AddEventHandler('onResourceStop', function(resName)
    if resName ~= GetCurrentResourceName() then return end
    if InvBridge and Core.SaveAllActivePlayers then
        pcall(function() Core:SaveAllActivePlayers() end)
    end
    InvDB.FlushAllDirtyStashes(Stashes)
end)

lib.callback.register('arcane_inventory:openContext', function(src, requestedId)
    if not InvServer.EnsurePlayerLoaded(src) then return nil end

    if requestedId and requestedId ~= '' and requestedId ~= '__personal__' then
        local okAccess, accessErr = ValidateContainerAccess(src, requestedId, 'open')
        if not okAccess then
            Core:Notify(src, accessErr or 'Non sei autorizzato ad aprire questo contenitore!', 'error')
            return nil
        end
    end

    local coreObj = Core:GetCoreObject()
    return {
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, requestedId),
        skillsDef = coreObj and coreObj.Skills or {}
    }
end)

lib.callback.register('arcane_inventory:upgradeSkill', function(src, skillId)
    local ok = Core:UpgradeSkillForPlayer(src, skillId)
    InvServer.SyncToCoreAndClient(src)
    return {
        ok = ok,
        player = InvServer.GetFullClientPayload(src)
    }
end)

lib.callback.register('arcane_inventory:moveItem', function(src, data)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(data) ~= 'table' then return { ok = false } end

    local rawFromId = data.fromContainer or 'player'
    local rawToId = data.toContainer or 'player'

    local okFrom, errFrom = ValidateContainerAccess(src, rawFromId, 'read')
    if not okFrom then
        if errFrom then Core:Notify(src, errFrom, 'error') end
        return { ok = false }
    end

    local okTo, errTo = ValidateContainerAccess(src, rawToId, 'write')
    if not okTo then
        if errTo then Core:Notify(src, errTo, 'error') end
        return { ok = false }
    end

    local fromInv = InvServer.GetContainerRef(src, rawFromId, { allowCreateDrop = false })
    local toInv = InvServer.GetContainerRef(src, rawToId, { allowCreateDrop = true })
    if not fromInv or not toInv then return { ok = false } end

    local fromKey, fromSlotVal
    if fromInv.type == 'equipment' then
        fromKey = tostring(data.fromSlot)
        if not EquipmentSlots[fromKey] then return { ok = false } end
        fromSlotVal = fromKey
    else
        local n = math.floor(tonumber(data.fromSlot) or 0)
        if n < 1 or n > fromInv.maxSlots then return { ok = false } end
        fromKey = tostring(n)
        fromSlotVal = n
    end

    local srcItem = fromInv.items[fromKey]
    if not srcItem then return { ok = false } end

    local srcDef = GetItemDefinition(srcItem.name)
    if not srcDef then return { ok = false } end

    local function isCarriedPersonalContainer(inv)
        if not inv then return false end
        if inv.type == 'player' or inv.type == 'equipment' then return true end
        local cid = tostring(inv.id or '')
        if cid:sub(1, 11) == 'stash_keys_' then
            return cid == (InvServer.GetPlayerKeyringStashId and InvServer.GetPlayerKeyringStashId(src) or '')
        end
        if cid:sub(1, 10) == 'stash_bag_' then
            return InvServer.PlayerCarriesBagStash and InvServer.PlayerCarriesBagStash(src, cid) or false
        end
        if cid:sub(1, 11) == 'stash_ammo_' then
            return InvServer.PlayerCarriesAmmoStash and InvServer.PlayerCarriesAmmoStash(src, cid) or false
        end
        return false
    end

    if InvServer.IsItemLocked(srcItem) then
        if data.autoFindSlot == true then
            Core:Notify(src, '🔒 Slot bloccato nei preferiti! Trascinalo manualmente o sbloccalo con ALT+Click.', 'warning', 2600)
            return { ok = false }
        end
        if fromInv.id ~= toInv.id and not (isCarriedPersonalContainer(fromInv) and isCarriedPersonalContainer(toInv)) then
            Core:Notify(src, '🔒 Oggetto bloccato nei preferiti! Sbloccalo (ALT+Click o Tasto Destro) prima di depositarlo o gettarlo.', 'warning', 3000)
            return { ok = false }
        end
    end

    local srcCurrAcc, srcCurrCfg = InvServer.GetCurrencyAccountForItemName(srcItem.name)
    if srcCurrAcc and srcCurrCfg then
        if isCarriedPersonalContainer(toInv) then
            local reqQty = math.min(srcItem.count or 1, math.max(1, math.floor(tonumber(data.count) or srcItem.count or 1)))
            if fromInv.type == 'psearch' then
                local okTake, takenAmt = InvServer.TakeSearchedCurrency(src, fromInv.targetId, srcCurrAcc, reqQty)
                if not okTake or takenAmt <= 0 then
                    Core:Notify(src, 'Impossibile prelevare questa valuta.', 'error')
                    return { ok = false }
                end
                Core:Notify(src, ('Hai prelevato %s (%s).'):format(InvServer.FormatCurrencyValue(srcCurrAcc, takenAmt), srcCurrCfg.label or srcCurrAcc), 'success', 2800)
            else
                local prevCount = srcItem.count or 1
                if reqQty >= prevCount then
                    fromInv.items[fromKey] = nil
                else
                    srcItem.count = prevCount - reqQty
                end
                if not InvServer.AddAccountBalance(src, srcCurrAcc, reqQty, 'Raccolta valuta contenitore') then
                    if fromInv.items[fromKey] then
                        fromInv.items[fromKey].count = prevCount
                    else
                        srcItem.count = prevCount
                        fromInv.items[fromKey] = srcItem
                    end
                    Core:Notify(src, 'Accredito valuta non riuscito.', 'error')
                    return { ok = false }
                end
                if fromInv.type == 'stash' then
                    InvDB.SaveStash(fromInv)
                    TriggerEvent('arcane:server:stashModified', src, fromInv.id)
                elseif fromInv.type == 'drop' then
                    InvServer.CleanupDropIfEmpty(fromInv.id)
                    if Drops[fromInv.id] then
                        TriggerClientEvent('arcane_inventory:client:syncDrops', -1, GetPublicDrops())
                    end
                end
                Core:Notify(src, ('Hai raccolto %s (%s).'):format(InvServer.FormatCurrencyValue(srcCurrAcc, reqQty), srcCurrCfg.label or srcCurrAcc), 'success', 2600)
            end

            InvServer.SyncToCoreAndClient(src)
            local activeIntId = (type(data.activeInternalId) == 'string' and data.activeInternalId ~= '') and data.activeInternalId or nil
            local intMap = InvServer.BuildInternalStashesMap(src, data.activeInternalIds, activeIntId)
            return {
                ok = true,
                player = InvServer.GetFullClientPayload(src),
                secondary = InvServer.BuildSecondaryPayload(src, data.activeSecondaryId),
                internalStash = activeIntId and intMap[activeIntId] or nil,
                internalStashes = intMap
            }
        end

        if fromInv.type == 'psearch' or toInv.type == 'psearch' then
            Core:Notify(src, 'Preleva la valuta direttamente nel tuo zaino per accreditarla nel portafoglio!', 'warning')
            return { ok = false }
        end
    end

    local baseMaxSlots = InvServer.GetBaseMaxSlots()
    local hotbarEnd = InvServer.GetHotbarSlots()

    if toInv.type == 'equipment' then
        local reqEqSlot = tostring(data.toSlot)
        if reqEqSlot == 'keys' then
            if srcItem.name ~= 'vehicle_key' then
                Core:Notify(src, 'Nello slot Chiavi Auto puoi inserire solo Chiavi dei Veicoli!', 'error')
                return { ok = false }
            end
            local kr = InvServer.GetPlayerKeyringStash(src)
            if not kr then return { ok = false } end
            toInv = kr
            data.autoFindSlot = true
        elseif reqEqSlot == 'back' and pState.equipment and pState.equipment.back and srcDef.equipSlot ~= 'back' then
            local backItem = pState.equipment.back
            local backDef = GetItemDefinition(backItem.name)
            if backDef and backDef.bagStash then
                backItem.metadata = backItem.metadata or {}
                if not backItem.metadata.bagStashId then
                    backItem.metadata.bagStashId = ('stash_bag_%06X%04X'):format(os.time() % 0xFFFFFF, math.random(0x1000, 0xFFFF))
                end
                local bagSt = InvServer.GetWornBagStash(src)
                if bagSt then
                    toInv = bagSt
                    data.autoFindSlot = true
                end
            end
        elseif reqEqSlot == 'ammo' and pState.equipment and pState.equipment.ammo and srcDef.equipSlot ~= 'ammo' then
            if srcDef.category ~= 'ammo' then
                Core:Notify(src, 'Nel Borsello / Giberna puoi inserire solo Munizioni!', 'error')
                return { ok = false }
            end
            local ammoSt = InvServer.GetWornAmmoStash(src)
            if ammoSt then
                toInv = ammoSt
                data.autoFindSlot = true
            end
        end
    end

    local toKey, toSlotVal
    if toInv.type == 'equipment' then
        toKey = tostring(data.toSlot)
        if not EquipmentSlots[toKey] then return { ok = false } end
        toSlotVal = toKey
    elseif data.splitToEmptySlot == true then
        local foundEmpty = nil
        if toInv.type == 'player' then
            for s = (hotbarEnd + 1), (toInv.maxSlots or baseMaxSlots) do
                if not toInv.items[tostring(s)] then foundEmpty = s break end
            end
            if not foundEmpty then
                for s = 1, hotbarEnd do
                    if not toInv.items[tostring(s)] then foundEmpty = s break end
                end
            end
        else
            for s = 1, (toInv.baseInvSlots or toInv.maxSlots or baseMaxSlots) do
                if not toInv.items[tostring(s)] then foundEmpty = s break end
            end
        end
        if not foundEmpty then
            local fullMsg = toInv.type == 'player'
                and 'Nessuno slot vuoto nello zaino per dividere lo stack!'
                or ('Nessuno slot vuoto in "%s" per dividere lo stack!'):format(toInv.label or 'questo contenitore')
            Core:Notify(src, fullMsg, 'error')
            return { ok = false }
        end
        toKey = tostring(foundEmpty)
        toSlotVal = foundEmpty
    elseif data.autoFindSlot == true and fromInv.id ~= toInv.id then
        local foundSlot = nil
        local searchSlotCap = toInv.baseInvSlots or toInv.maxSlots or baseMaxSlots
        if srcDef.stack ~= false and srcItem.stack ~= false then
            for s = 1, searchSlotCap do
                local ex = toInv.items[tostring(s)]
                if ex and CanStackItems(ex, srcItem, srcDef) then
                    foundSlot = s
                    break
                end
            end
        end
        if not foundSlot then
            if toInv.type == 'player' then
                for s = (hotbarEnd + 1), (toInv.maxSlots or baseMaxSlots) do
                    if not toInv.items[tostring(s)] then foundSlot = s break end
                end
                if not foundSlot then
                    for s = 1, hotbarEnd do
                        if not toInv.items[tostring(s)] then foundSlot = s break end
                    end
                end
            else
                for s = 1, searchSlotCap do
                    if not toInv.items[tostring(s)] then foundSlot = s break end
                end
            end
        end
        if not foundSlot then
            local fullMsg = toInv.type == 'player'
                and 'Nessuno slot libero nel tuo zaino!'
                or ('Nessuno slot libero in "%s"!'):format(toInv.label or 'questo contenitore')
            Core:Notify(src, fullMsg, 'error')
            return { ok = false }
        end
        toKey = tostring(foundSlot)
        toSlotVal = foundSlot
    else
        local n = math.floor(tonumber(data.toSlot) or 0)
        if n < 1 or n > toInv.maxSlots then return { ok = false } end
        toKey = tostring(n)
        toSlotVal = n
    end

    if fromInv.id == toInv.id and fromKey == toKey then
        return {
            ok = true,
            player = InvServer.GetFullClientPayload(src),
            secondary = InvServer.BuildSecondaryPayload(src, data.activeSecondaryId)
        }
    end

    local dstItem = toInv.items[toKey]
    local dstDef = dstItem and GetItemDefinition(dstItem.name) or nil

    if dstItem
        and (srcItem.name == 'duct_tape' or srcItem.name == 'repair_kit')
        and isCarriedPersonalContainer(fromInv)
        and isCarriedPersonalContainer(toInv)
        and InvServer.IsItemRepairable
        and InvServer.IsItemRepairable(dstDef)
    then
        local dstDur = (type(dstItem.metadata) == 'table' and dstItem.metadata.durability ~= nil) and tonumber(dstItem.metadata.durability) or 100
        if dstDur < 100 and dstItem ~= srcItem then
            local okRep, repMsg = InvServer.PerformTargetedRepair(src, dstItem, dstDef, fromInv, fromKey)
            if not okRep then
                if repMsg then Core:Notify(src, repMsg, 'error', 3800) end
                return { ok = false }
            end
            if toInv.type == 'stash' then
                InvDB.SaveStash(toInv)
                TriggerEvent('arcane:server:stashModified', src, toInv.id)
            end
            InvServer.SyncToCoreAndClient(src)
            if repMsg then Core:Notify(src, repMsg, 'success', 3500) end

            local activeIntId = (type(data.activeInternalId) == 'string' and data.activeInternalId ~= '') and data.activeInternalId or nil
            local intMap = InvServer.BuildInternalStashesMap(src, data.activeInternalIds, activeIntId)
            return {
                ok = true,
                player = InvServer.GetFullClientPayload(src),
                secondary = InvServer.BuildSecondaryPayload(src, data.activeSecondaryId),
                internalStash = activeIntId and intMap[activeIntId] or nil,
                internalStashes = intMap
            }
        elseif toInv.type == 'equipment' then
            Core:Notify(src, ('"%s" è già al 100%% di integrità!'):format(dstItem.label or dstDef.label), 'inform', 2600)
            return { ok = false }
        end
    end

    if toInv.type == 'psearch' and tonumber(toKey) and tonumber(toKey) > (toInv.baseInvSlots or baseMaxSlots) then
        Core:Notify(src, 'Gli slot equipaggiamento del soggetto possono solo essere prelevati!', 'warning')
        return { ok = false }
    end
    if fromInv.type == 'psearch' and tonumber(fromKey) and tonumber(fromKey) > (fromInv.baseInvSlots or baseMaxSlots) and dstItem ~= nil then
        Core:Notify(src, 'Sposta l\'equipaggiamento del soggetto su uno slot vuoto del tuo zaino!', 'warning')
        return { ok = false }
    end

    if toInv.id:sub(1, 11) == 'stash_ammo_' and srcDef.category ~= 'ammo' then
        Core:Notify(src, 'Nel Borsello / Giberna puoi riporre solo Munizioni!', 'error')
        return { ok = false }
    end
    if fromInv.id:sub(1, 11) == 'stash_ammo_' and dstItem and (not dstDef or dstDef.category ~= 'ammo') then
        Core:Notify(src, 'Nel Borsello / Giberna puoi riporre solo Munizioni!', 'error')
        return { ok = false }
    end

    if toInv.id:sub(1, 11) == 'stash_keys_' and srcItem.name ~= 'vehicle_key' then
        Core:Notify(src, 'Nel Portachiavi Auto puoi riporre solo le Chiavi dei Veicoli!', 'error')
        return { ok = false }
    end
    if fromInv.id:sub(1, 11) == 'stash_keys_' and dstItem and dstItem.name ~= 'vehicle_key' then
        Core:Notify(src, 'Nel Portachiavi Auto puoi riporre solo le Chiavi dei Veicoli!', 'error')
        return { ok = false }
    end

    if toInv.id:sub(1, 10) == 'stash_bag_' then
        if srcDef.bagStash ~= nil or (srcItem.metadata and srcItem.metadata.bagStashId == toInv.id) then
            Core:Notify(src, 'Non puoi inserire uno zaino dentro un altro zaino!', 'error')
            return { ok = false }
        end
    end
    if fromInv.id:sub(1, 10) == 'stash_bag_' and dstDef and dstDef.bagStash ~= nil then
        Core:Notify(src, 'Non puoi scambiare con un altro zaino qui dentro!', 'error')
        return { ok = false }
    end

    if toInv.type == 'equipment' and srcDef.equipSlot ~= toKey then
        Core:Notify(src, ('Non puoi indossare "%s" in questo slot!'):format(srcItem.label), 'error')
        return { ok = false }
    end

    if fromInv.type == 'equipment' and dstItem and (not dstDef or dstDef.equipSlot ~= fromKey) then
        Core:Notify(src, 'Puoi scambiare questo slot solo con un capo dello stesso tipo!', 'error')
        return { ok = false }
    end

    local moveCount = (toInv.type == 'equipment' or fromInv.type == 'equipment')
        and 1
        or math.min(srcItem.count, math.max(1, math.floor(tonumber(data.count) or srcItem.count)))

    local isStackMerge = (dstItem ~= nil)
        and (toInv.type ~= 'equipment')
        and (fromInv.type ~= 'equipment')
        and CanStackItems(dstItem, srcItem, srcDef)
    local isSwap = (dstItem ~= nil) and (not isStackMerge)

    if isSwap and moveCount ~= srcItem.count then
        return { ok = false }
    end

    local srcUnitWeight = (srcDef and srcDef.weight) or srcItem.weight or 0
    local dstUnitWeight = dstItem and ((dstDef and dstDef.weight) or dstItem.weight or 0) or 0

    if (toInv.type == 'drop' or toInv.type == 'stash' or toInv.type == 'loot' or toInv.type == 'psearch') and fromInv.id ~= toInv.id then
        local curDestWeight = InvServer.CalculateCurrentWeight(toInv.items)
        local removedFromDest = isSwap and (dstUnitWeight * (dstItem.count or 1)) or 0
        local maxDestWeight = tonumber(toInv.maxWeight) or 60000
        local freeDestWeight = maxDestWeight - (curDestWeight - removedFromDest)

        if not isSwap and srcUnitWeight > 0 and (srcUnitWeight * moveCount) > freeDestWeight then
            local fitCount = math.floor(freeDestWeight / srcUnitWeight)
            if fitCount >= 1 then
                moveCount = fitCount
            end
        end

        local destWeight = curDestWeight + (srcUnitWeight * moveCount) - removedFromDest
        if destWeight > maxDestWeight then
            Core:Notify(src, ('"%s" ha raggiunto il peso massimo!'):format(toInv.label or 'Contenitore'), 'error')
            return { ok = false }
        end
    end

    if isSwap and (fromInv.type == 'drop' or fromInv.type == 'stash' or fromInv.type == 'loot' or fromInv.type == 'psearch') and fromInv.id ~= toInv.id then
        local curSrcWeight = InvServer.CalculateCurrentWeight(fromInv.items)
        local projectedSrcWeight = curSrcWeight - (srcUnitWeight * moveCount) + (dstUnitWeight * (dstItem.count or 1))
        if projectedSrcWeight > (tonumber(fromInv.maxWeight) or 60000) then
            Core:Notify(src, ('"%s" non ha abbastanza capacità per questo scambio!'):format(fromInv.label or 'Contenitore'), 'error')
            return { ok = false }
        end
    end

    local currentPlayerMaxWeight = InvServer.CalculateMaxWeight(src)
    local simulatedEquip = {}
    for k, v in pairs(pState.equipment or {}) do
        simulatedEquip[k] = v
    end
    if fromInv.type == 'equipment' then simulatedEquip[fromKey] = dstItem or nil end
    if toInv.type == 'equipment' then simulatedEquip[toKey] = srcItem end

    local projectedPlayerMaxWeight = InvServer.CalculateMaxWeight(src, simulatedEquip)
    local currentPlayerWeight = InvServer.CalculateCurrentWeight(pState.inventory)

    if fromInv.type ~= 'player' and toInv.type == 'player' and not isSwap and srcUnitWeight > 0 then
        local freePlayerWeight = projectedPlayerMaxWeight - currentPlayerWeight
        if (srcUnitWeight * moveCount) > freePlayerWeight then
            local fitCount = math.floor(freePlayerWeight / srcUnitWeight)
            if fitCount >= 1 then
                moveCount = fitCount
            end
        end
    end

    local projectedPlayerWeight = currentPlayerWeight
    if fromInv.type == 'player' and toInv.type ~= 'player' then
        local incomingSwapWeight = isSwap and (dstUnitWeight * (dstItem.count or 1)) or 0
        projectedPlayerWeight = currentPlayerWeight - (srcUnitWeight * moveCount) + incomingSwapWeight
    elseif fromInv.type ~= 'player' and toInv.type == 'player' then
        local outgoingSwapWeight = isSwap and (dstUnitWeight * (dstItem.count or 1)) or 0
        projectedPlayerWeight = currentPlayerWeight + (srcUnitWeight * moveCount) - outgoingSwapWeight
    end

    local playerWeightIncreased = projectedPlayerWeight > currentPlayerWeight
    local playerCapacityReduced = projectedPlayerMaxWeight < currentPlayerMaxWeight

    if projectedPlayerWeight > projectedPlayerMaxWeight and (playerWeightIncreased or playerCapacityReduced) then
        Core:Notify(src, 'Peso massimo dello zaino superato! Indossa uno zaino o libera spazio.', 'error')
        return { ok = false }
    end

    if not dstItem then
        if moveCount == srcItem.count then
            fromInv.items[fromKey] = nil
            srcItem.slot = toSlotVal
            toInv.items[toKey] = srcItem
        else
            srcItem.count = srcItem.count - moveCount
            local split = table.clone(srcItem)
            split.metadata = table.clone(srcItem.metadata or {})
            split.slot = toSlotVal
            split.count = moveCount
            toInv.items[toKey] = split
        end
    elseif isStackMerge then
        dstItem.count = dstItem.count + moveCount
        srcItem.count = srcItem.count - moveCount
        if srcItem.count <= 0 then
            fromInv.items[fromKey] = nil
        end
    elseif moveCount == srcItem.count then
        fromInv.items[fromKey] = dstItem
        dstItem.slot = fromSlotVal
        toInv.items[toKey] = srcItem
        srcItem.slot = toSlotVal
    else
        return { ok = false }
    end

    if fromInv.type == 'player' and toInv.type ~= 'player' and srcItem.weapon then
        if GetItemCount(src, srcItem.name) <= 0 then
            TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', src, srcItem.name)
        end
    end

    if fromInv.type == 'psearch' and InvInternal and InvInternal.CommitPlayerSearchContainer then
        InvInternal.CommitPlayerSearchContainer(src, fromInv)
    end
    if toInv.type == 'psearch' and toInv.id ~= fromInv.id and InvInternal and InvInternal.CommitPlayerSearchContainer then
        InvInternal.CommitPlayerSearchContainer(src, toInv)
    end

    if fromInv.type == 'stash' then
        InvDB.SaveStash(fromInv)
        TriggerEvent('arcane:server:stashModified', src, fromInv.id)
    end
    if toInv.type == 'stash' and toInv.id ~= fromInv.id then
        InvDB.SaveStash(toInv)
        TriggerEvent('arcane:server:stashModified', src, toInv.id)
    end

    if fromInv.type == 'drop' then InvServer.CleanupDropIfEmpty(fromInv.id) end
    if toInv.type == 'drop' then
        TriggerClientEvent('arcane_inventory:client:syncDrops', -1, GetPublicDrops())
    end

    InvServer.SyncToCoreAndClient(src)

    local activeIntId = (type(data.activeInternalId) == 'string' and data.activeInternalId ~= '') and data.activeInternalId or nil
    local intMap = InvServer.BuildInternalStashesMap(src, data.activeInternalIds, activeIntId)
    local activeSecId = data.activeSecondaryId
    if not activeSecId or activeSecId == '' then
        if (toInv.type == 'drop' or toInv.type == 'stash' or toInv.type == 'loot' or toInv.type == 'psearch') and toInv.id ~= activeIntId and not intMap[toInv.id] then
            activeSecId = toInv.id
        elseif (fromInv.type == 'drop' or fromInv.type == 'stash' or fromInv.type == 'loot' or fromInv.type == 'psearch') and fromInv.id ~= activeIntId and not intMap[fromInv.id] then
            activeSecId = fromInv.id
        end
    end

    return {
        ok = true,
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, activeSecId),
        internalStash = activeIntId and intMap[activeIntId] or nil,
        internalStashes = intMap
    }
end)

lib.callback.register('arcane_inventory:takeAll', function(src, containerId)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(containerId) ~= 'string' then return { ok = false } end
    if containerId == 'player' or containerId == 'equipment' then return { ok = false } end

    local okAccess, accessErr = ValidateContainerAccess(src, containerId, 'write')
    if not okAccess then
        Core:Notify(src, accessErr or 'Non hai il permesso di accedere a questo contenitore!', 'error')
        return { ok = false }
    end

    local srcInv = InvServer.GetContainerRef(src, containerId, { allowCreateDrop = false })
    if not srcInv or not srcInv.items then return { ok = false } end

    local movedAny = false
    local blockedBySpace = false
    local maxScan = srcInv.maxSlots or InvServer.GetBaseMaxSlots()

    for s = 1, maxScan do
        local key = tostring(s)
        local item = srcInv.items[key]
        if item and (tonumber(item.count) or 0) > 0 and not (srcInv.type == 'stash' and InvServer.IsItemLocked(item)) then
            local currAcc = InvServer.GetCurrencyAccountForItemName(item.name)
            if srcInv.type == 'psearch' and currAcc then
                local okTake = InvServer.TakeSearchedCurrency(src, srcInv.targetId, currAcc, item.count)
                if okTake then
                    srcInv.items[key] = nil
                    movedAny = true
                end
            elseif CanCarryItem(src, item.name, item.count, item.metadata) then
                local okAdd = AddItem(src, item.name, item.count, item.metadata, nil, { skipSync = true })
                if okAdd then
                    srcInv.items[key] = nil
                    movedAny = true
                else
                    blockedBySpace = true
                end
            else
                blockedBySpace = true
            end
        end
    end

    if movedAny then
        if srcInv.type == 'psearch' and InvInternal and InvInternal.CommitPlayerSearchContainer then
            InvInternal.CommitPlayerSearchContainer(src, srcInv)
        elseif srcInv.type == 'stash' then
            InvDB.SaveStash(srcInv)
            TriggerEvent('arcane:server:stashModified', src, srcInv.id)
        elseif srcInv.type == 'drop' then
            InvServer.CleanupDropIfEmpty(srcInv.id)
        end
        InvServer.SyncToCoreAndClient(src)
    end

    if blockedBySpace and movedAny then
        Core:Notify(src, 'Hai preso ciò che entrava (zaino pieno per il resto).', 'warning')
    elseif blockedBySpace and not movedAny then
        Core:Notify(src, 'Zaino pieno o peso massimo raggiunto!', 'error')
    end

    return {
        ok = true,
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, containerId)
    }
end)

lib.callback.register('arcane_inventory:dropToGround', function(src, data)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(data) ~= 'table' then return { ok = false } end

    local rawFromId = data.fromContainer or 'player'
    local okAccess, accessErr = ValidateContainerAccess(src, rawFromId, 'write')
    if not okAccess then
        if accessErr then Core:Notify(src, accessErr, 'error') end
        return { ok = false }
    end

    local fromInv = InvServer.GetContainerRef(src, rawFromId, { allowCreateDrop = false })
    if not fromInv then return { ok = false } end
    if fromInv.type == 'drop' then
        Core:Notify(src, 'Questo oggetto si trova già a terra.', 'inform')
        return { ok = false }
    end
    if fromInv.type == 'psearch' then
        Core:Notify(src, 'Preleva prima dal soggetto prima di gettare a terra!', 'warning')
        return { ok = false }
    end

    local fromKey = fromInv.type == 'equipment'
        and tostring(data.fromSlot)
        or tostring(math.floor(tonumber(data.fromSlot) or 0))
    local srcItem = fromInv.items[fromKey]
    if not srcItem then return { ok = false } end

    if InvServer.IsItemLocked(srcItem) then
        Core:Notify(src, '🔒 Oggetto bloccato nei preferiti! Sbloccalo (ALT+Click o Tasto Destro) prima di buttarlo a terra.', 'warning', 2800)
        return { ok = false }
    end

    local srcDef = GetItemDefinition(srcItem.name)
    if not srcDef then return { ok = false } end

    if fromInv.type == 'equipment' then
        local simEq = {}
        for k, v in pairs(pState.equipment or {}) do
            if k ~= fromKey then simEq[k] = v end
        end
        if InvServer.CalculateCurrentWeight(pState.inventory) > InvServer.CalculateMaxWeight(src, simEq) then
            Core:Notify(src, 'Stai trasportando troppo peso nello zaino per togliere questo equipaggiamento!', 'error')
            return { ok = false }
        end
    end

    local dropCount = fromInv.type == 'equipment'
        and 1
        or math.min(srcItem.count or 1, math.max(1, math.floor(tonumber(data.count) or srcItem.count or 1)))

    local metaCopy = table.clone(srcItem.metadata or {})
    if dropCount >= (srcItem.count or 1) then
        fromInv.items[fromKey] = nil
    else
        srcItem.count = (srcItem.count or 1) - dropCount
    end

    if fromInv.type == 'player' and srcItem.weapon and GetItemCount(src, srcItem.name) <= 0 then
        TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', src, srcItem.name)
    end
    if fromInv.type == 'psearch' and InvInternal and InvInternal.CommitPlayerSearchContainer then
        InvInternal.CommitPlayerSearchContainer(src, fromInv)
    end

    if fromInv.type == 'stash' then
        InvDB.SaveStash(fromInv)
        TriggerEvent('arcane:server:stashModified', src, fromInv.id)
    end

    local createdDropId = InvServer.AddOrMergeToNearbyGroundDrop(src, srcDef, dropCount, metaCopy)
    InvServer.SyncToCoreAndClient(src)
    Core:Notify(src, ('Hai posato a terra: %s (x%d)'):format(srcItem.label or srcDef.label, dropCount), 'inform', 2400)

    local activeSecId = data.activeSecondaryId
    if not activeSecId or activeSecId == '' or (activeSecId:sub(1, 5) == 'drop_' and not Drops[activeSecId]) then
        activeSecId = createdDropId
    end
    local activeIntId = (type(data.activeInternalId) == 'string' and data.activeInternalId ~= '') and data.activeInternalId or nil
    local intMap = InvServer.BuildInternalStashesMap(src, data.activeInternalIds, activeIntId)

    return {
        ok = true,
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, activeSecId),
        internalStash = activeIntId and intMap[activeIntId] or nil,
        internalStashes = intMap
    }
end)

lib.callback.register('arcane_inventory:currencyAction', function(src, data)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(data) ~= 'table' then return { ok = false } end
    if not InvServer.IsPlayerAliveForInventory(src) then return { ok = false } end
    if PlayerTradeMap[src] then
        Core:Notify(src, 'Completa o annulla prima lo scambio in corso!', 'warning')
        return { ok = false }
    end

    local accountKey = tostring(data.account or '')
    local cCfg = InvServer.GetCurrencyConfig(accountKey)
    if not cCfg then
        Core:Notify(src, 'Valuta non disponibile per questa operazione.', 'error')
        return { ok = false }
    end

    local amount = math.floor(tonumber(data.amount) or 0)
    if amount <= 0 then
        Core:Notify(src, 'Inserisci un importo valido superiore a zero.', 'warning')
        return { ok = false }
    end

    local curBal = InvServer.GetAccountBalance(src, accountKey)
    if curBal < amount then
        Core:Notify(src, ('Saldo %s insufficiente (%s disponibili).'):format(cCfg.label or accountKey, InvServer.FormatCurrencyValue(accountKey, curBal)), 'error')
        return { ok = false }
    end

    local action = tostring(data.action or '')
    local tokDef = cCfg.tokenItem and GetItemDefinition(cCfg.tokenItem) or nil
    local activeSecId = data.activeSecondaryId

    if action == 'drop' then
        if cCfg.allowDrop == false or not tokDef then
            Core:Notify(src, 'Questa valuta non può essere posata a terra.', 'error')
            return { ok = false }
        end
        if not InvServer.RemoveAccountBalance(src, accountKey, amount, 'Valuta posata a terra') then
            return { ok = false }
        end
        local dropId = InvServer.AddOrMergeToNearbyGroundDrop(src, tokDef, amount, { durability = 100 })
        if not dropId then
            InvServer.AddAccountBalance(src, accountKey, amount, 'Ripristino posa valuta')
            return { ok = false }
        end
        if not activeSecId or activeSecId == '' or (tostring(activeSecId):sub(1, 5) == 'drop_' and not Drops[activeSecId]) then
            activeSecId = dropId
        end
        InvServer.SyncToCoreAndClient(src)
        Core:Notify(src, ('Hai posato a terra %s (%s).'):format(InvServer.FormatCurrencyValue(accountKey, amount), cCfg.label or accountKey), 'inform', 3000)

    elseif action == 'stash' then
        if cCfg.allowStash == false or not tokDef then
            Core:Notify(src, 'Questa valuta non può essere depositata nei contenitori.', 'error')
            return { ok = false }
        end
        local targetCid = tostring(data.targetContainer or activeSecId or '')
        if targetCid == '' or targetCid == 'player' or targetCid == 'equipment'
            or targetCid:sub(1, 11) == 'stash_keys_'
            or targetCid:sub(1, 11) == 'stash_ammo_'
            or targetCid:sub(1, 10) == 'stash_bag_'
        then
            Core:Notify(src, 'Apri prima una Cassa, Armadio o Bagagliaio a sinistra per depositare valuta!', 'warning')
            return { ok = false }
        end
        local okAccess, accessErr = ValidateContainerAccess(src, targetCid, 'write')
        if not okAccess then
            Core:Notify(src, accessErr or 'Non hai accesso a questo contenitore!', 'error')
            return { ok = false }
        end
        local dstInv = InvServer.GetContainerRef(src, targetCid, { allowCreateDrop = false })
        if not dstInv or dstInv.type ~= 'stash' then
            Core:Notify(src, 'Puoi depositare valuta solo in Casse, Armadi o Bagagliai persistenti!', 'warning')
            return { ok = false }
        end

        local capSlots = dstInv.maxSlots or InvServer.GetBaseMaxSlots()
        local probe = { name = tokDef.name, stack = true, metadata = { durability = 100 } }
        local mergeSlot = nil
        local emptySlot = nil
        for s = 1, capSlots do
            local ex = dstInv.items[tostring(s)]
            if ex and CanStackItems(ex, probe) then
                mergeSlot = s
                break
            elseif not ex and not emptySlot then
                emptySlot = s
            end
        end
        local chosenSlot = mergeSlot or emptySlot
        if not chosenSlot then
            Core:Notify(src, ('Nessuno slot libero in "%s"!'):format(dstInv.label or 'Contenitore'), 'error')
            return { ok = false }
        end

        if not InvServer.RemoveAccountBalance(src, accountKey, amount, 'Deposito valuta in contenitore') then
            return { ok = false }
        end

        local sKey = tostring(chosenSlot)
        if mergeSlot and dstInv.items[sKey] then
            dstInv.items[sKey].count = (tonumber(dstInv.items[sKey].count) or 0) + amount
            dstInv.items[sKey].customBadge = InvServer.FormatCurrencyValue(accountKey, dstInv.items[sKey].count)
        else
            dstInv.items[sKey] = InvServer.MakeSlotItem(tokDef, chosenSlot, amount, { durability = 100 })
        end

        InvDB.SaveStash(dstInv)
        TriggerEvent('arcane:server:stashModified', src, dstInv.id)
        InvServer.SyncToCoreAndClient(src)
        Core:Notify(src, ('Depositati %s (%s) in "%s".'):format(InvServer.FormatCurrencyValue(accountKey, amount), cCfg.label or accountKey, dstInv.label or 'Deposito'), 'success', 3000)

    elseif action == 'give' then
        if cCfg.allowGive == false then
            Core:Notify(src, 'Questa valuta non può essere ceduta.', 'error')
            return { ok = false }
        end
        local targetId = tonumber(data.targetId)
        if not targetId or targetId == src then return { ok = false } end
        local maxDist = (InvServer.GetLimit and InvServer.GetLimit('TradeMaxDistance', 3.8)) or 3.8
        if InvServer.GetDistanceToPartner(src, targetId) > (maxDist + 0.5) then
            Core:Notify(src, 'Il giocatore selezionato è troppo lontano!', 'error')
            return { ok = false }
        end

        local isBot = (targetId == -1)
        if isBot then
            local bot = TestTradeBots[src]
            if not bot or not bot.active then
                Core:Notify(src, 'Il Bot di test non è attivo.', 'error')
                return { ok = false }
            end
            if not InvServer.RemoveAccountBalance(src, accountKey, amount, 'Consegna valuta a Bot') then
                return { ok = false }
            end
            bot.accounts = type(bot.accounts) == 'table' and bot.accounts or {}
            bot.accounts[accountKey] = (tonumber(bot.accounts[accountKey]) or 0) + amount
            InvServer.SyncToCoreAndClient(src)
            TriggerClientEvent('arcane_inventory:client:playGiveAnim', src, true)
            Core:Notify(src, ('Hai consegnato %s (%s) a %s!'):format(InvServer.FormatCurrencyValue(accountKey, amount), cCfg.label or accountKey, bot.name), 'success', 3500)
        else
            if not InvServer.IsPlayerAliveAndReady(targetId) then
                Core:Notify(src, 'Il destinatario non è in grado di ricevere denaro ora.', 'warning')
                return { ok = false }
            end
            if not InvServer.RemoveAccountBalance(src, accountKey, amount, 'Consegna valuta mano-a-mano') then
                return { ok = false }
            end
            if not InvServer.AddAccountBalance(targetId, accountKey, amount, 'Ricevuta valuta mano-a-mano') then
                InvServer.AddAccountBalance(src, accountKey, amount, 'Ripristino consegna valuta')
                Core:Notify(src, 'Impossibile completare il passaggio di valuta.', 'error')
                return { ok = false }
            end

            InvServer.SyncToCoreAndClient(src)
            InvServer.SyncToCoreAndClient(targetId)
            TriggerClientEvent('arcane_inventory:client:playGiveAnim', src, false)
            TriggerClientEvent('arcane_inventory:client:playGiveAnim', targetId, false)

            local senderName = InvServer.GetPublicTradeDisplayName(src, false, nil)
            local targetName = InvServer.GetPublicTradeDisplayName(targetId, false, nil)
            local fmtVal = InvServer.FormatCurrencyValue(accountKey, amount)
            Core:Notify(src, ('Hai consegnato %s (%s) a %s.'):format(fmtVal, cCfg.label or accountKey, targetName), 'success', 3400)
            Core:Notify(targetId, ('Hai ricevuto %s (%s) da %s.'):format(fmtVal, cCfg.label or accountKey, senderName), 'success', 3600)
        end
    else
        return { ok = false }
    end

    local activeIntId = (type(data.activeInternalId) == 'string' and data.activeInternalId ~= '') and data.activeInternalId or nil
    local intMap = InvServer.BuildInternalStashesMap(src, data.activeInternalIds, activeIntId)

    return {
        ok = true,
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, activeSecId),
        internalStash = activeIntId and intMap[activeIntId] or nil,
        internalStashes = intMap
    }
end)

lib.callback.register('arcane_inventory:dismantleItem', function(src, data)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(data) ~= 'table' then return { ok = false } end

    local rawFromId = data.fromContainer or 'player'
    local okAccess, accessErr = ValidateContainerAccess(src, rawFromId, 'write')
    if not okAccess then
        if accessErr then Core:Notify(src, accessErr, 'error') end
        return { ok = false }
    end

    local fromInv = InvServer.GetContainerRef(src, rawFromId, { allowCreateDrop = false })
    if not fromInv then return { ok = false } end
    if fromInv.type == 'psearch' then
        Core:Notify(src, 'Preleva prima l\'oggetto nel tuo zaino per poterlo scomporre!', 'warning')
        return { ok = false }
    end

    local fromKey = fromInv.type == 'equipment'
        and tostring(data.fromSlot)
        or tostring(math.floor(tonumber(data.fromSlot) or 0))
    local srcItem = fromInv.items[fromKey]
    if not srcItem then return { ok = false } end

    if InvServer.IsItemLocked(srcItem) then
        Core:Notify(src, '🔒 Oggetto bloccato nei preferiti! Sbloccalo (ALT+Click o Tasto Destro) prima di scomporlo.', 'warning', 2800)
        return { ok = false }
    end

    local srcDef = GetItemDefinition(srcItem.name)
    local recipe = GetDismantleRecipe and GetDismantleRecipe(srcItem.name) or nil
    if not srcDef or not recipe then
        Core:Notify(src, 'Questo oggetto non può essere scomposto in materiali.', 'error')
        return { ok = false }
    end

    if srcDef.bagStash and srcItem.metadata and type(srcItem.metadata.bagStashId) == 'string' then
        local bagSt = PeekPersistentStash(srcItem.metadata.bagStashId)
        if bagSt and type(bagSt.items) == 'table' and next(bagSt.items) ~= nil then
            Core:Notify(src, 'Svuota prima lo scomparto interno dello zaino prima di scomporlo!', 'error')
            return { ok = false }
        end
    end
    if srcDef.ammoStash and srcItem.metadata and type(srcItem.metadata.ammoStashId) == 'string' then
        local ammoSt = PeekPersistentStash(srcItem.metadata.ammoStashId)
        if ammoSt and type(ammoSt.items) == 'table' and next(ammoSt.items) ~= nil then
            Core:Notify(src, 'Svuota prima le munizioni dal borsello/giberna prima di scomporlo!', 'error')
            return { ok = false }
        end
    end

    if fromInv.type == 'equipment' then
        local simEq = {}
        for k, v in pairs(pState.equipment or {}) do
            if k ~= fromKey then simEq[k] = v end
        end
        if InvServer.CalculateCurrentWeight(pState.inventory) > InvServer.CalculateMaxWeight(src, simEq) then
            Core:Notify(src, 'Stai trasportando troppo peso per togliere e scomporre questo capo!', 'error')
            return { ok = false }
        end
    end

    local durPct = tonumber(srcItem.metadata and srcItem.metadata.durability) or 100
    local durFactor = durPct < 40 and math.max(0.5, durPct / 100.0) or 1.0

    local recoveredAttachments = {}
    if srcItem.weapon and srcItem.metadata and type(srcItem.metadata.attachments) == 'table' then
        for _, attItemCode in pairs(srcItem.metadata.attachments) do
            if type(attItemCode) == 'string' and GetItemDefinition(attItemCode) then
                recoveredAttachments[#recoveredAttachments + 1] = attItemCode
            end
        end
    end

    if (srcItem.count or 1) <= 1 then
        fromInv.items[fromKey] = nil
    else
        srcItem.count = srcItem.count - 1
    end

    if fromInv.type == 'player' and srcItem.weapon and GetItemCount(src, srcItem.name) <= 0 then
        TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', src, srcItem.name)
    end
    if fromInv.type == 'stash' then
        InvDB.SaveStash(fromInv)
        TriggerEvent('arcane:server:stashModified', src, fromInv.id)
    elseif fromInv.type == 'drop' then
        InvServer.CleanupDropIfEmpty(fromInv.id)
    end

    local overflowGround = {}
    local summaryParts = {}

    for _, attCode in ipairs(recoveredAttachments) do
        local aDef = GetItemDefinition(attCode)
        if aDef then
            if not AddItem(src, attCode, 1, { durability = 100 }, nil, { skipSync = true }) then
                overflowGround[#overflowGround + 1] = { def = aDef, count = 1 }
            end
            summaryParts[#summaryParts + 1] = ('1x %s'):format(aDef.label)
        end
    end

    for _, entry in ipairs(recipe) do
        local matDef = GetItemDefinition(entry.item)
        if matDef then
            local yieldCount = math.max(1, math.floor((entry.count or 1) * durFactor + 0.4))
            if not AddItem(src, matDef.name, yieldCount, { durability = 100 }, nil, { skipSync = true }) then
                overflowGround[#overflowGround + 1] = { def = matDef, count = yieldCount }
            end
            summaryParts[#summaryParts + 1] = ('%dx %s'):format(yieldCount, matDef.label)
        end
    end

    local lastDropId = nil
    for _, ov in ipairs(overflowGround) do
        lastDropId = InvServer.AddOrMergeToNearbyGroundDrop(src, ov.def, ov.count, { durability = 100 })
    end

    InvServer.SyncToCoreAndClient(src)
    pcall(function() Core:AddXP(src, 8, 'Scomposizione materiali') end)

    if #overflowGround > 0 then
        Core:Notify(src, ('Scomposto %s ➔ %s (eccedenza posata a terra)'):format(srcItem.label or srcDef.label, table.concat(summaryParts, ', ')), 'warning', 4200)
    else
        Core:Notify(src, ('Scomposto %s ➔ %s'):format(srcItem.label or srcDef.label, table.concat(summaryParts, ', ')), 'success', 3600)
    end

    local activeSecId = data.activeSecondaryId
    if lastDropId and (not activeSecId or activeSecId == '' or (activeSecId:sub(1, 5) == 'drop_' and not Drops[activeSecId])) then
        activeSecId = lastDropId
    end
    local activeIntId = (type(data.activeInternalId) == 'string' and data.activeInternalId ~= '') and data.activeInternalId or nil
    local intMap = InvServer.BuildInternalStashesMap(src, data.activeInternalIds, activeIntId)

    return {
        ok = true,
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, activeSecId),
        internalStash = activeIntId and intMap[activeIntId] or nil,
        internalStashes = intMap
    }
end)

local SortCategoryRank = {
    weapon = 1,
    ammo = 2,
    medical = 3,
    food = 4,
    drink = 5,
    clothing = 6,
    attachment = 7,
    gear = 8,
    material = 9,
    misc = 10
}

lib.callback.register('arcane_inventory:toggleItemLock', function(src, data)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(data) ~= 'table' then return { ok = false } end

    local containerId = tostring(data.containerId or 'player')
    local okAccess, accessErr = ValidateContainerAccess(src, containerId, 'write')
    if not okAccess then
        if accessErr then Core:Notify(src, accessErr, 'error') end
        return { ok = false }
    end

    local invRef = InvServer.GetContainerRef(src, containerId, { allowCreateDrop = false })
    if not invRef or invRef.type == 'drop' or invRef.type == 'loot' or invRef.type == 'psearch' then
        Core:Notify(src, 'Puoi bloccare oggetti solo nello zaino, nell\'equipaggiamento o nei depositi salvati.', 'warning')
        return { ok = false }
    end

    local key = invRef.type == 'equipment'
        and tostring(data.slot)
        or tostring(math.floor(tonumber(data.slot) or 0))
    local item = invRef.items and invRef.items[key] or nil
    if not item then return { ok = false } end

    item.metadata = type(item.metadata) == 'table' and item.metadata or { durability = 100 }
    local nextLocked = not (item.metadata.locked == true)
    item.metadata.locked = nextLocked and true or nil

    if invRef.type == 'stash' then
        InvDB.SaveStash(invRef)
        TriggerEvent('arcane:server:stashModified', src, invRef.id)
    else
        InvServer.SyncToCoreAndClient(src)
    end

    local activeIntId = (type(data.activeInternalId) == 'string' and data.activeInternalId ~= '') and data.activeInternalId or nil
    local intMap = InvServer.BuildInternalStashesMap(src, data.activeInternalIds, activeIntId)

    return {
        ok = true,
        locked = nextLocked,
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, data.activeSecondaryId),
        internalStash = activeIntId and intMap[activeIntId] or nil,
        internalStashes = intMap
    }
end)

local function cloneItemValue(v, depth)
    if type(v) ~= 'table' then return v end
    depth = (depth or 0) + 1
    if depth > 8 then return v end
    local copy = {}
    for k, sub in pairs(v) do
        copy[k] = cloneItemValue(sub, depth)
    end
    return copy
end

function SortContainerItems(src, containerId)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return false, 'not_loaded' end

    containerId = tostring(containerId or 'player')
    local okAccess, accessErr = ValidateContainerAccess(src, containerId, 'write')
    if not okAccess then
        return false, accessErr or 'Non hai accesso a questo contenitore!'
    end

    local invRef = InvServer.GetContainerRef(src, containerId, { allowCreateDrop = false })
    if not invRef or (invRef.type ~= 'player' and invRef.type ~= 'stash') then
        return false, 'Questo contenitore non supporta l\'ordinamento automatico.'
    end

    local startSlot = invRef.type == 'player' and (InvServer.GetHotbarSlots() + 1) or 1
    local endSlot = invRef.type == 'player' and InvServer.GetBaseMaxSlots() or (tonumber(invRef.maxSlots) or 30)
    if endSlot < startSlot then
        return true, nil
    end

    local freeSlots = {}
    local unlockedList = {}
    local beforeTotals = {}
    local beforeDistinct = 0

    for s = startSlot, endSlot do
        local key = tostring(s)
        local it = invRef.items[key]
        if not it then
            freeSlots[#freeSlots + 1] = s
        elseif not InvServer.IsItemLocked(it) then
            local def = GetItemDefinition(it.name)
            local canonName = (def and def.name) or tostring(it.name or '')
            if canonName == '' then
                return false, 'Oggetto non valido rilevato durante il riordino.'
            end
            local qty = math.max(1, math.floor(tonumber(it.count) or 1))
            if beforeTotals[canonName] == nil then
                beforeDistinct = beforeDistinct + 1
                beforeTotals[canonName] = 0
            end
            beforeTotals[canonName] = beforeTotals[canonName] + qty

            local cloned = cloneItemValue(it, 0)
            cloned.name = canonName
            cloned.count = qty
            if def and not cloned.category then
                cloned.category = def.category
            end

            freeSlots[#freeSlots + 1] = s
            unlockedList[#unlockedList + 1] = cloned
        end
    end

    if #unlockedList == 0 then
        return true, nil
    end

    local consolidated = {}
    for i = 1, #unlockedList do
        local it = unlockedList[i]
        local def = GetItemDefinition(it.name)
        local merged = false
        if def and def.stack ~= false and it.stack ~= false then
            for j = 1, #consolidated do
                local ex = consolidated[j]
                if ex.name == it.name and CanStackItems(ex, it) then
                    ex.count = (tonumber(ex.count) or 1) + (tonumber(it.count) or 1)
                    merged = true
                    break
                end
            end
        end
        if not merged then
            consolidated[#consolidated + 1] = it
        end
    end

    if #consolidated > #freeSlots then
        return false, 'Impossibile consolidare gli slot durante il riordino.'
    end

    local afterTotals = {}
    local afterDistinct = 0
    for i = 1, #consolidated do
        local entry = consolidated[i]
        local canonName = tostring(entry.name or '')
        local qty = math.max(1, math.floor(tonumber(entry.count) or 1))
        if afterTotals[canonName] == nil then
            afterDistinct = afterDistinct + 1
            afterTotals[canonName] = 0
        end
        afterTotals[canonName] = afterTotals[canonName] + qty
    end

    if beforeDistinct ~= afterDistinct then
        return false, 'Verifica integrità fallita durante il riordino: nessun oggetto modificato.'
    end
    for canonName, expectedQty in pairs(beforeTotals) do
        if afterTotals[canonName] ~= expectedQty then
            return false, 'Verifica quantità fallita durante il riordino: nessun oggetto modificato.'
        end
    end

    table.sort(consolidated, function(a, b)
        local catA = SortCategoryRank[tostring(a.category or 'misc')] or 10
        local catB = SortCategoryRank[tostring(b.category or 'misc')] or 10
        if catA ~= catB then return catA < catB end

        local lblA = tostring(a.label or a.name or ''):lower()
        local lblB = tostring(b.label or b.name or ''):lower()
        if lblA ~= lblB then return lblA < lblB end

        local nameA = tostring(a.name or '')
        local nameB = tostring(b.name or '')
        if nameA ~= nameB then return nameA < nameB end

        local cntA = tonumber(a.count) or 1
        local cntB = tonumber(b.count) or 1
        if cntA ~= cntB then return cntA > cntB end

        local durA = tonumber(a.metadata and a.metadata.durability) or 100
        local durB = tonumber(b.metadata and b.metadata.durability) or 100
        if durA ~= durB then return durA > durB end

        return (tonumber(a.slot) or 0) < (tonumber(b.slot) or 0)
    end)

    for idx = 1, #freeSlots do
        invRef.items[tostring(freeSlots[idx])] = nil
    end

    for idx = 1, #consolidated do
        local destSlot = freeSlots[idx]
        if destSlot then
            local entry = consolidated[idx]
            entry.slot = destSlot
            invRef.items[tostring(destSlot)] = entry
        end
    end

    if invRef.type == 'stash' then
        InvDB.SaveStash(invRef)
        TriggerEvent('arcane:server:stashModified', src, invRef.id)
    else
        InvServer.SyncToCoreAndClient(src)
    end

    return true, nil
end

lib.callback.register('arcane_inventory:sortContainer', function(src, data)
    local containerId = (type(data) == 'table' and data.containerId) or 'player'
    local ok, err = SortContainerItems(src, containerId)
    if not ok then
        if err then Core:Notify(src, err, 'error') end
        return { ok = false }
    end

    local activeSecId = type(data) == 'table' and data.activeSecondaryId or nil
    local activeIntId = (type(data) == 'table' and type(data.activeInternalId) == 'string' and data.activeInternalId ~= '') and data.activeInternalId or nil
    local intMap = InvServer.BuildInternalStashesMap(src, type(data) == 'table' and data.activeInternalIds or nil, activeIntId)

    return {
        ok = true,
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, activeSecId),
        internalStash = activeIntId and intMap[activeIntId] or nil,
        internalStashes = intMap
    }
end)

exports('SortContainerItems', SortContainerItems)
exports('BuildStarterInventory', InvServer.BuildStarterInventory)
exports('BuildStarterEquipment', InvServer.BuildStarterEquipment)
exports('SanitizeItems', InvServer.SanitizeItems)
exports('SanitizeEquipment', InvServer.SanitizeEquipment)
exports('CalculateMaxWeight', InvServer.CalculateMaxWeight)
exports('CalculateCurrentWeight', InvServer.CalculateCurrentWeight)

exports('GetInventory', function(src)
    local p = InvServer.EnsurePlayerLoaded(src)
    return p and p.inventory or {}
end)

exports('GetEquipment', function(src)
    local p = InvServer.EnsurePlayerLoaded(src)
    return p and p.equipment or {}
end)

exports('GetEquippedItem', GetEquippedItem)
exports('DegradeEquippedItem', InvServer.DegradeEquippedItem)
exports('GetEffectiveEquippedArmor', InvServer.GetEffectiveEquippedArmor)
exports('ApplyOutfitPreset', InvServer.ApplyOutfitPreset)

exports('GetItemCount', GetItemCount)
exports('GetItemByName', GetItemByName)
exports('GetItemBySlot', GetItemBySlot)
exports('CanCarryItem', CanCarryItem)
exports('CanStackItems', CanStackItems)
exports('AddItem', AddItem)
exports('AddItemsBatch', AddItemsBatch)
exports('RemoveItem', RemoveItem)
exports('ClearInventory', ClearInventory)
exports('DropPlayerLootOnDeath', DropPlayerLootOnDeath)
exports('RegisterUsableItem', RegisterUsableItem)
exports('IsItemUsable', IsItemUsable)
exports('UseItem', UseItem)

exports('HasItems', function(src, list)
    if type(list) ~= 'table' then return false, {} end
    local missing, ok = {}, true
    for name, count in pairs(list) do
        local need = math.floor(tonumber(count) or 0)
        if need > 0 then
            local have = GetItemCount(src, name)
            if have < need then
                ok = false
                missing[name] = need - have
            end
        end
    end
    return ok, missing
end)

exports('RemoveItems', RemoveItems)

exports('CreateDrop', CreateDropFromItems)
exports('RegisterLootContainer', RegisterLootContainer)
exports('GetLootContainerStatus', GetLootContainerStatus)

exports('RegisterStashGuard', function(prefix, cb)
    local safeCb = InvServer.WrapStashGuardCallback(cb)
    if type(prefix) ~= 'string' or prefix == '' or not safeCb then return false end
    StashGuards[prefix] = safeCb
    return true
end)

exports('ValidateContainerAccess', ValidateContainerAccess)

exports('StashExists', function(stashId)
    if type(stashId) ~= 'string' or stashId == '' then return false end
    if stashId:sub(1, 6) ~= 'stash_' then stashId = 'stash_' .. stashId end
    if Stashes[stashId] ~= nil then return true end
    return PeekPersistentStash(stashId) ~= nil
end)

exports('CreateStash', function(stashId, label, maxSlots, maxWeight, owner)
    return EnsurePersistentStash(stashId, label, maxSlots or 30, maxWeight or 50000, owner) ~= nil
end)

exports('UpdateStashCapacity', UpdateStashCapacity)

exports('OpenCustomStash', function(src, stashId, label, maxSlots, maxWeight, owner)
    if type(stashId) ~= 'string' or stashId == '' then return false end
    if stashId:sub(1, 6) ~= 'stash_' then stashId = 'stash_' .. stashId end
    EnsurePersistentStash(stashId, label or 'Contenitore', maxSlots or 30, maxWeight or 50000, owner)
    TriggerClientEvent('arcane_inventory:client:openStash', tonumber(src), stashId, true)
    return true
end)

exports('GetStashItems', GetStashItems)
exports('ConsumeStashItem', ConsumeStashItem)
exports('AddStashItem', AddStashItem)
exports('GetVehicleTrunkCapacity', GetVehicleTrunkCapacity)
exports('OpenVehicleTrunk', OpenVehicleTrunk)
exports('DeleteStash', DeleteStash)

exports('GetPlayerAndContainersPool', GetPlayerAndContainersPool)
exports('RemoveItemsFromPool', RemoveItemsFromPool)
exports('PlayerHasVehicleKey', PlayerHasVehicleKey)

InvInternal = {
    Core = Core,
    ensurePlayerLoaded = InvServer.EnsurePlayerLoaded,
    getContainerRef = InvServer.GetContainerRef,
    getFullClientPayload = InvServer.GetFullClientPayload,
    buildSecondaryPayload = InvServer.BuildSecondaryPayload,
    buildInternalStashesMap = InvServer.BuildInternalStashesMap,
    syncToCoreAndClient = InvServer.SyncToCoreAndClient,
    calculateCurrentWeight = InvServer.CalculateCurrentWeight,
    calculateMaxWeight = InvServer.CalculateMaxWeight,
    makeSlotItem = InvServer.MakeSlotItem,
    annotateUsableFlags = InvServer.AnnotateUsableFlags,
    isEquipSlotLootable = InvServer.IsEquipSlotLootable
}
