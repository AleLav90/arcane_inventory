local Core = InvServer.Core

function InvServer.NormalizeKeyPlate(plate)
    if not plate then return '' end
    return (tostring(plate):gsub('%s+', ''):upper())
end

function InvServer.GetPlayerKeyringStashId(src)
    local info = Core:GetPlayerInfo(src)
    local snap = (not info) and Core:GetSurvivorSnapshot(src) or nil
    local rawOwner = (info and (info.stateId or info.identifier))
        or (snap and (snap.stateId or snap.identifier))
        or tostring(src)
    local safeKey = tostring(rawOwner):gsub('[^%w_]', '_')
    local ownerIdent = (info and info.identifier) or (snap and snap.identifier) or nil
    return ('stash_keys_%s'):format(safeKey), ownerIdent
end

function InvServer.GetPlayerKeyringStash(src)
    if not InvServer.EnsurePlayerLoaded(src) then return nil end
    local stashId, ownerIdent = InvServer.GetPlayerKeyringStashId(src)
    local slots = InvServer.GetLimit('KeyringSlots', 10)
    local maxW = InvServer.GetLimit('KeyringMaxWeight', 5000)
    return EnsurePersistentStash(stashId, 'Portachiavi Auto', slots, maxW, ownerIdent)
end

function InvServer.BuildKeyringSummary(src)
    local maxSlots = InvServer.GetLimit('KeyringSlots', 10)
    local st = InvServer.GetPlayerKeyringStash(src)
    if not st or type(st.items) ~= 'table' then
        return { id = nil, count = 0, maxSlots = maxSlots, plates = {} }
    end
    local count = 0
    local plates = {}
    for _, it in pairs(st.items) do
        if type(it) == 'table' and it.name == 'vehicle_key' and (tonumber(it.count) or 0) > 0 then
            count = count + 1
            local kp = it.metadata and InvServer.NormalizeKeyPlate(it.metadata.plate) or ''
            if kp ~= '' then
                plates[kp] = true
            end
        end
    end
    return {
        id = st.id,
        count = count,
        maxSlots = st.maxSlots or maxSlots,
        plates = plates
    }
end

function PlayerHasVehicleKey(src, plate)
    local norm = InvServer.NormalizeKeyPlate(plate)
    if norm == '' then return false end
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return false end

    for _, it in pairs(pState.inventory or {}) do
        if type(it) == 'table' and it.name == 'vehicle_key' and (tonumber(it.count) or 0) > 0 then
            if InvServer.NormalizeKeyPlate(it.metadata and it.metadata.plate) == norm then
                return true
            end
        end
    end

    for _, eq in pairs(pState.equipment or {}) do
        if type(eq) == 'table' and eq.name == 'vehicle_key' and (tonumber(eq.count) or 0) > 0 then
            if InvServer.NormalizeKeyPlate(eq.metadata and eq.metadata.plate) == norm then
                return true
            end
        end
    end

    local kr = InvServer.GetPlayerKeyringStash(src)
    if kr and type(kr.items) == 'table' then
        for _, it in pairs(kr.items) do
            if type(it) == 'table' and it.name == 'vehicle_key' and (tonumber(it.count) or 0) > 0 then
                if InvServer.NormalizeKeyPlate(it.metadata and it.metadata.plate) == norm then
                    return true
                end
            end
        end
    end
    return false
end

function InvServer.PlayerCarriesBagStash(src, bagStashId)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(bagStashId) ~= 'string' then return false end
    local back = pState.equipment and pState.equipment.back
    if back and back.metadata and back.metadata.bagStashId == bagStashId then
        return true
    end
    for _, it in pairs(pState.inventory or {}) do
        if type(it) == 'table' and it.metadata and it.metadata.bagStashId == bagStashId then
            return true
        end
    end
    return false
end

function InvServer.GetWornBagStash(src)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or not pState.equipment or not pState.equipment.back then return nil end
    local backItem = pState.equipment.back
    local def = GetItemDefinition(backItem.name)
    if not def or not def.bagStash then return nil end
    local bagId = backItem.metadata and backItem.metadata.bagStashId
    if not bagId or bagId == '' then return nil end
    local shortCode = bagId:sub(-6)
    return EnsurePersistentStash(
        bagId,
        ('%s [#%s]'):format(backItem.label or def.label, shortCode),
        def.bagStash.slots or 12,
        def.bagStash.maxWeight or 15000
    )
end

function InvServer.PlayerCarriesAmmoStash(src, ammoStashId)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(ammoStashId) ~= 'string' then return false end
    local wornPouch = pState.equipment and pState.equipment.ammo
    if wornPouch and wornPouch.metadata and wornPouch.metadata.ammoStashId == ammoStashId then
        return true
    end
    for _, it in pairs(pState.inventory or {}) do
        if type(it) == 'table' and it.metadata and it.metadata.ammoStashId == ammoStashId then
            return true
        end
    end
    return false
end

function InvServer.GetWornAmmoStash(src)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or not pState.equipment or not pState.equipment.ammo then return nil end
    local ammoEq = pState.equipment.ammo
    local def = GetItemDefinition(ammoEq.name)
    if not def or not def.ammoStash then return nil end
    ammoEq.metadata = ammoEq.metadata or {}
    if not ammoEq.metadata.ammoStashId or ammoEq.metadata.ammoStashId == '' then
        ammoEq.metadata.ammoStashId = ('stash_ammo_%06X%04X'):format(os.time() % 0xFFFFFF, math.random(0x1000, 0xFFFF))
    end
    local ammoId = ammoEq.metadata.ammoStashId
    local shortCode = ammoId:sub(-6)
    return EnsurePersistentStash(
        ammoId,
        ('%s [#%s]'):format(ammoEq.label or def.label, shortCode),
        def.ammoStash.slots or 6,
        def.ammoStash.maxWeight or 6000
    )
end

function GetEquippedItem(src, equipSlot)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return nil end
    return pState.equipment and pState.equipment[equipSlot] or nil
end

function InvServer.DegradeEquippedItem(src, equipSlot, amount)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or not pState.equipment or not pState.equipment[equipSlot] then return false end
    local eqItem = pState.equipment[equipSlot]
    eqItem.metadata = eqItem.metadata or {}
    local cur = tonumber(eqItem.metadata.durability)
    if cur == nil then cur = 100 end
    eqItem.metadata.durability = math.max(0, math.floor((cur - (tonumber(amount) or 1)) + 0.5))
    InvServer.SyncToCoreAndClient(src)
    return true, eqItem.metadata.durability
end

local ArmoredEquipSlotOrder = { 'body', 'head', 'feet', 'legs', 'hands', 'face', 'back' }

function InvServer.ComputeItemEffectiveArmor(item, def)
    def = def or (item and item.name and GetItemDefinition(item.name)) or nil
    local bonus = tonumber(def and def.armorBonus) or 0
    if bonus <= 0 or type(item) ~= 'table' then
        return 0, 0, bonus
    end
    local dur = (type(item.metadata) == 'table' and item.metadata.durability ~= nil)
        and tonumber(item.metadata.durability)
        or 100
    dur = math.max(0, math.min(100, dur or 0))
    if dur <= 0 then
        return 0, 0, bonus
    end
    return math.max(1, math.floor((bonus * (dur / 100.0)) + 0.5)), dur, bonus
end

function InvServer.GetEffectiveEquippedArmor(src)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(pState.equipment) ~= 'table' then return 0 end
    local total = 0
    for _, slotName in ipairs(ArmoredEquipSlotOrder) do
        local eqItem = pState.equipment[slotName]
        if eqItem then
            local eff = InvServer.ComputeItemEffectiveArmor(eqItem)
            total = total + eff
        end
    end
    return math.min(100, total)
end

function InvServer.DegradeEquippedArmorFromDamage(src, rawArmorLost)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(pState.equipment) ~= 'table' then return false, 0 end

    local lossPoints = math.floor(tonumber(rawArmorLost) or 0)
    if lossPoints <= 0 then
        return true, InvServer.GetEffectiveEquippedArmor(src)
    end

    local activePieces = {}
    local totalEffArmor = 0

    for _, slotName in ipairs(ArmoredEquipSlotOrder) do
        local eqItem = pState.equipment[slotName]
        if type(eqItem) == 'table' and eqItem.name then
            local def = GetItemDefinition(eqItem.name)
            local eff, curDur, bonus = InvServer.ComputeItemEffectiveArmor(eqItem, def)
            if eff > 0 and curDur > 0 and bonus > 0 then
                totalEffArmor = totalEffArmor + eff
                activePieces[#activePieces + 1] = {
                    slot = slotName,
                    item = eqItem,
                    def = def,
                    eff = eff,
                    curDur = curDur,
                    bonus = bonus
                }
            end
        end
    end

    if totalEffArmor <= 0 or #activePieces == 0 then
        return false, 0
    end

    local clampedLoss = math.min(totalEffArmor, math.min(100, lossPoints))
    local anyChanged = false
    local largestPiece = activePieces[1]

    for i = 1, #activePieces do
        local p = activePieces[i]
        if p.eff > largestPiece.eff then
            largestPiece = p
        end
        local sharePoints = clampedLoss * (p.eff / totalEffArmor)
        local durDrop = (sharePoints / p.bonus) * 100.0
        local nextDur = math.max(0, math.min(100, math.floor((p.curDur - durDrop) + 0.5)))
        if nextDur < p.curDur then
            p.item.metadata = type(p.item.metadata) == 'table' and p.item.metadata or {}
            p.item.metadata.durability = nextDur
            anyChanged = true
            if nextDur <= 0 then
                Core:Notify(src, ('⚠️ %s si è distrutto (0%% integrità)! Riparalo per ripristinare la corazza.'):format(p.item.label or p.def.label), 'warning', 5000)
            end
        end
    end

    if not anyChanged and largestPiece and largestPiece.curDur > 0 then
        largestPiece.item.metadata = type(largestPiece.item.metadata) == 'table' and largestPiece.item.metadata or {}
        local nextDur = math.max(0, math.floor(largestPiece.curDur - 1))
        largestPiece.item.metadata.durability = nextDur
        anyChanged = true
        if nextDur <= 0 then
            Core:Notify(src, ('⚠️ %s si è distrutto (0%% integrità)! Riparalo per ripristinare la corazza.'):format(largestPiece.item.label or largestPiece.def.label), 'warning', 5000)
        end
    end

    if anyChanged then
        InvServer.SyncToCoreAndClient(src)
    end
    return true, InvServer.GetEffectiveEquippedArmor(src)
end

lib.callback.register('arcane_inventory:degradeEquippedArmor', function(src, rawArmorLost)
    local ok, newEff = InvServer.DegradeEquippedArmorFromDamage(src, rawArmorLost)
    if not ok then
        return { ok = false }
    end
    return {
        ok = true,
        effectiveArmor = newEff,
        player = InvServer.GetFullClientPayload(src)
    }
end)

function InvServer.IsItemRepairable(def)
    if not def then return false end
    if def.category == 'food' or def.category == 'drink' or def.category == 'medical' or def.category == 'ammo' then
        return false
    end
    if (tonumber(def.armorBonus) or 0) > 0 then return true end
    if def.weapon == true then return true end
    if (tonumber(def.degrade) or 0) > 0 then return true end
    return false
end

local function countCarriedMaterial(src, itemName)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return 0 end
    local total = 0
    for _, it in pairs(pState.inventory or {}) do
        if type(it) == 'table' and it.name == itemName and (tonumber(it.count) or 0) > 0 then
            total = total + (tonumber(it.count) or 0)
        end
    end
    local wornBag = InvServer.GetWornBagStash(src)
    if wornBag and type(wornBag.items) == 'table' then
        for _, it in pairs(wornBag.items) do
            if type(it) == 'table' and it.name == itemName and (tonumber(it.count) or 0) > 0 then
                total = total + (tonumber(it.count) or 0)
            end
        end
    end
    return total
end

local function consumeCarriedMaterial(src, itemName, qty)
    local need = math.max(1, math.floor(tonumber(qty) or 1))
    if countCarriedMaterial(src, itemName) < need then
        return false
    end
    local pState = InvServer.EnsurePlayerLoaded(src)
    local maxSlots = InvServer.GetBaseMaxSlots()

    for s = 1, maxSlots do
        if need <= 0 then break end
        local k = tostring(s)
        local it = pState.inventory[k]
        if type(it) == 'table' and it.name == itemName and (tonumber(it.count) or 0) > 0 then
            local take = math.min(need, tonumber(it.count) or 0)
            if (it.count - take) <= 0 then
                pState.inventory[k] = nil
            else
                it.count = it.count - take
            end
            need = need - take
        end
    end

    if need > 0 then
        local wornBag = InvServer.GetWornBagStash(src)
        if wornBag and type(wornBag.items) == 'table' then
            local bagDirty = false
            for k, bIt in pairs(wornBag.items) do
                if need <= 0 then break end
                if type(bIt) == 'table' and bIt.name == itemName and (tonumber(bIt.count) or 0) > 0 then
                    local take = math.min(need, tonumber(bIt.count) or 0)
                    if (bIt.count - take) <= 0 then
                        wornBag.items[k] = nil
                    else
                        bIt.count = bIt.count - take
                    end
                    need = need - take
                    bagDirty = true
                end
            end
            if bagDirty then
                InvDB.SaveStash(wornBag)
            end
        end
    end
    return need <= 0
end

local function consumeRepairKitDurability(src, excludeItemRef, durCost)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return false end
    local cost = math.max(5, math.floor(tonumber(durCost) or 15))

    for _, it in pairs(pState.inventory or {}) do
        if type(it) == 'table' and it ~= excludeItemRef and it.name == 'repair_kit' and (tonumber(it.count) or 0) > 0 then
            local cur = (type(it.metadata) == 'table' and it.metadata.durability ~= nil) and tonumber(it.metadata.durability) or 100
            if cur > 0 then
                it.metadata = type(it.metadata) == 'table' and it.metadata or {}
                it.metadata.durability = math.max(0, math.floor(cur - cost))
                return true
            end
        end
    end

    local wornBag = InvServer.GetWornBagStash(src)
    if wornBag and type(wornBag.items) == 'table' then
        for _, bIt in pairs(wornBag.items) do
            if type(bIt) == 'table' and bIt ~= excludeItemRef and bIt.name == 'repair_kit' and (tonumber(bIt.count) or 0) > 0 then
                local cur = (type(bIt.metadata) == 'table' and bIt.metadata.durability ~= nil) and tonumber(bIt.metadata.durability) or 100
                if cur > 0 then
                    bIt.metadata = type(bIt.metadata) == 'table' and bIt.metadata or {}
                    bIt.metadata.durability = math.max(0, math.floor(cur - cost))
                    InvDB.SaveStash(wornBag)
                    return true
                end
            end
        end
    end
    return false
end

function InvServer.PerformTargetedRepair(src, targetItem, targetDef, directToolInv, directToolKey)
    if not InvServer.IsPlayerAliveForInventory(src) then
        return false, 'Non puoi riparare equipaggiamento in queste condizioni!'
    end
    targetDef = targetDef or (targetItem and GetItemDefinition(targetItem.name)) or nil
    if not targetItem or not InvServer.IsItemRepairable(targetDef) then
        return false, 'Questo oggetto non richiede riparazioni.'
    end

    targetItem.metadata = type(targetItem.metadata) == 'table' and targetItem.metadata or { durability = 100 }
    local curDur = tonumber(targetItem.metadata.durability)
    if curDur == nil then curDur = 100 end
    curDur = math.max(0, math.min(100, curDur))

    if curDur >= 100 then
        return false, ('"%s" è già al 100%% di integrità!'):format(targetItem.label or targetDef.label)
    end

    local engLvl = 0
    pcall(function()
        engLvl = Core:GetSkillLevel(src, 'engineering') or 0
    end)
    local skillBonusPct = engLvl * 3
    local isArmorOrMask = ((tonumber(targetDef.armorBonus) or 0) > 0) or (targetDef.name == 'gas_mask')
    local isHeavyArmor = (tonumber(targetDef.armorBonus) or 0) >= 15
    local gain = 0
    local usedDesc = nil

    if directToolInv and directToolKey then
        local toolItem = directToolInv.items and directToolInv.items[directToolKey]
        if not toolItem or toolItem == targetItem then
            return false, 'Strumento di riparazione non valido.'
        end
        if toolItem.name == 'duct_tape' then
            if (tonumber(toolItem.count) or 0) <= 1 then
                directToolInv.items[directToolKey] = nil
            else
                toolItem.count = toolItem.count - 1
            end
            if directToolInv.type == 'stash' then InvDB.SaveStash(directToolInv) end
            gain = (isHeavyArmor and 45 or 50) + skillBonusPct
            usedDesc = '1x Nastro Isolante'
        elseif toolItem.name == 'repair_kit' then
            local kitDur = (type(toolItem.metadata) == 'table' and toolItem.metadata.durability ~= nil) and tonumber(toolItem.metadata.durability) or 100
            if kitDur <= 0 then
                return false, 'Questa Cassetta Attrezzi è scarica/usurata (0%)!'
            end
            toolItem.metadata = type(toolItem.metadata) == 'table' and toolItem.metadata or {}
            toolItem.metadata.durability = math.max(0, math.floor(kitDur - 15))
            if directToolInv.type == 'stash' then InvDB.SaveStash(directToolInv) end
            gain = 65 + skillBonusPct
            usedDesc = 'Cassetta Attrezzi (-15% usura)'
        else
            return false, 'Trascina Nastro Isolante o Cassetta Attrezzi per riparare.'
        end
    else
        local hasTape = countCarriedMaterial(src, 'duct_tape')
        local hasCloth = countCarriedMaterial(src, 'cloth')
        local hasScrap = countCarriedMaterial(src, 'scrap_metal')

        if isHeavyArmor then
            if hasTape >= 1 and hasScrap >= 1 and hasCloth >= 1 then
                consumeCarriedMaterial(src, 'duct_tape', 1)
                consumeCarriedMaterial(src, 'scrap_metal', 1)
                consumeCarriedMaterial(src, 'cloth', 1)
                gain = 70 + skillBonusPct
                usedDesc = '1x Nastro + 1x Rottami + 1x Stracci'
            elseif hasTape >= 1 and (hasScrap >= 1 or hasCloth >= 1) then
                consumeCarriedMaterial(src, 'duct_tape', 1)
                if hasScrap >= 1 then
                    consumeCarriedMaterial(src, 'scrap_metal', 1)
                    usedDesc = '1x Nastro + 1x Rottami'
                else
                    consumeCarriedMaterial(src, 'cloth', 1)
                    usedDesc = '1x Nastro + 1x Stracci'
                end
                gain = 55 + skillBonusPct
            elseif hasTape >= 1 then
                consumeCarriedMaterial(src, 'duct_tape', 1)
                gain = 40 + skillBonusPct
                usedDesc = '1x Nastro Isolante'
            elseif hasCloth >= 2 and hasScrap >= 2 then
                consumeCarriedMaterial(src, 'cloth', 2)
                consumeCarriedMaterial(src, 'scrap_metal', 2)
                gain = 45 + skillBonusPct
                usedDesc = '2x Stracci + 2x Rottami Metallici'
            elseif consumeRepairKitDurability(src, targetItem, 15) then
                gain = 65 + skillBonusPct
                usedDesc = 'Cassetta Attrezzi (-15% usura)'
            else
                return false, 'Materiali insufficienti! Serve 1x Nastro Isolante, oppure 2x Stracci + 2x Rottami Metallici, o una Cassetta Attrezzi.'
            end
        elseif isArmorOrMask then
            if hasTape >= 1 and hasCloth >= 1 then
                consumeCarriedMaterial(src, 'duct_tape', 1)
                consumeCarriedMaterial(src, 'cloth', 1)
                gain = 65 + skillBonusPct
                usedDesc = '1x Nastro + 1x Stracci'
            elseif hasTape >= 1 then
                consumeCarriedMaterial(src, 'duct_tape', 1)
                gain = 50 + skillBonusPct
                usedDesc = '1x Nastro Isolante'
            elseif hasCloth >= 2 and hasScrap >= 1 then
                consumeCarriedMaterial(src, 'cloth', 2)
                consumeCarriedMaterial(src, 'scrap_metal', 1)
                gain = 50 + skillBonusPct
                usedDesc = '2x Stracci + 1x Rottami'
            elseif consumeRepairKitDurability(src, targetItem, 15) then
                gain = 70 + skillBonusPct
                usedDesc = 'Cassetta Attrezzi (-15% usura)'
            else
                return false, 'Materiali insufficienti! Serve 1x Nastro Isolante, oppure 2x Stracci + 1x Rottami Metallici, o una Cassetta Attrezzi.'
            end
        else
            if hasTape >= 1 and hasScrap >= 1 then
                consumeCarriedMaterial(src, 'duct_tape', 1)
                consumeCarriedMaterial(src, 'scrap_metal', 1)
                gain = 65 + skillBonusPct
                usedDesc = '1x Nastro + 1x Rottami'
            elseif hasTape >= 1 then
                consumeCarriedMaterial(src, 'duct_tape', 1)
                gain = 45 + skillBonusPct
                usedDesc = '1x Nastro Isolante'
            elseif consumeRepairKitDurability(src, targetItem, 15) then
                gain = 70 + skillBonusPct
                usedDesc = 'Cassetta Attrezzi (-15% usura)'
            elseif hasScrap >= 2 then
                consumeCarriedMaterial(src, 'scrap_metal', 2)
                gain = 40 + skillBonusPct
                usedDesc = '2x Rottami Metallici'
            else
                return false, 'Materiali insufficienti! Serve 1x Nastro Isolante, oppure 2x Rottami Metallici, o una Cassetta Attrezzi.'
            end
        end
    end

    local nextDur = math.min(100, math.floor(curDur + gain))
    targetItem.metadata.durability = nextDur
    Core:AddXP(src, 15, 'Riparazione equipaggiamento')
    return true, ('Riparato %s: %d%% → %d%% (%s)'):format(targetItem.label or targetDef.label, math.floor(curDur), nextDur, usedDesc or 'Riparazione')
end

lib.callback.register('arcane_inventory:repairItem', function(src, data)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(data) ~= 'table' then return { ok = false } end

    local containerId = tostring(data.fromContainer or 'player')
    local okAccess, accessErr = ValidateContainerAccess(src, containerId, 'write')
    if not okAccess then
        if accessErr then Core:Notify(src, accessErr, 'error') end
        return { ok = false }
    end

    local invRef = InvServer.GetContainerRef(src, containerId, { allowCreateDrop = false })
    if not invRef or invRef.type == 'drop' or invRef.type == 'loot' or invRef.type == 'psearch' then
        Core:Notify(src, 'Riponi prima l\'oggetto nello zaino o indossalo per ripararlo.', 'warning')
        return { ok = false }
    end

    local slotKey = invRef.type == 'equipment'
        and tostring(data.fromSlot)
        or tostring(math.floor(tonumber(data.fromSlot) or 0))
    local targetItem = invRef.items and invRef.items[slotKey] or nil
    if not targetItem then return { ok = false } end
    local targetDef = GetItemDefinition(targetItem.name)

    local okRepair, msg = InvServer.PerformTargetedRepair(src, targetItem, targetDef)
    if not okRepair then
        if msg then Core:Notify(src, msg, 'error', 4200) end
        return { ok = false }
    end

    if invRef.type == 'stash' then
        InvDB.SaveStash(invRef)
        TriggerEvent('arcane:server:stashModified', src, invRef.id)
    end
    InvServer.SyncToCoreAndClient(src)
    if msg then Core:Notify(src, msg, 'success', 3500) end

    local activeIntId = (type(data.activeInternalId) == 'string' and data.activeInternalId ~= '') and data.activeInternalId or nil
    local intMap = InvServer.BuildInternalStashesMap(src, data.activeInternalIds, activeIntId)
    return {
        ok = true,
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, data.activeSecondaryId),
        internalStash = activeIntId and intMap[activeIntId] or nil,
        internalStashes = intMap
    }
end)

function InvServer.ApplyOutfitPreset(src, desiredSlots)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(desiredSlots) ~= 'table' then
        return false, 'Inventario non pronto.'
    end

    local maxSlots = InvServer.GetBaseMaxSlots()
    local swapped = 0
    local missing = 0

    for slotName in pairs(WardrobeSlotSet) do
        local wantName = desiredSlots[slotName]
        local curEq = pState.equipment[slotName]

        if wantName == 'none' or wantName == '' or wantName == nil then
            if curEq then
                local freeIdx = nil
                for s = 1, maxSlots do
                    if not pState.inventory[tostring(s)] then
                        freeIdx = tostring(s)
                        break
                    end
                end
                if freeIdx then
                    local simEq = table.clone(pState.equipment or {})
                    simEq[slotName] = nil
                    local newMaxW = InvServer.CalculateMaxWeight(src, simEq)
                    local projW = InvServer.CalculateCurrentWeight(pState.inventory) + (curEq.weight or 0)
                    if projW <= newMaxW then
                        curEq.slot = tonumber(freeIdx)
                        pState.inventory[freeIdx] = curEq
                        pState.equipment[slotName] = nil
                        swapped = swapped + 1
                    end
                end
            end
        elseif not curEq or curEq.name ~= wantName then
            local foundSlotKey, foundItem = nil, nil
            for s = 1, maxSlots do
                local k = tostring(s)
                local it = pState.inventory[k]
                if it and it.name == wantName then
                    local def = GetItemDefinition(it.name)
                    if def and def.equipSlot == slotName then
                        foundSlotKey = k
                        foundItem = it
                        break
                    end
                end
            end

            if foundItem and foundSlotKey then
                if curEq then
                    curEq.slot = tonumber(foundSlotKey)
                    pState.inventory[foundSlotKey] = curEq
                else
                    pState.inventory[foundSlotKey] = nil
                end
                foundItem.slot = slotName
                pState.equipment[slotName] = foundItem
                swapped = swapped + 1
            else
                missing = missing + 1
            end
        end
    end

    if swapped > 0 then
        InvServer.SyncToCoreAndClient(src)
    end
    return true, swapped, missing
end

function InvServer.QuickEquipFromSlot(src, invSlotNum)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return false end
    local key = InvServer.SlotKey(invSlotNum)
    local item = pState.inventory[key]
    if not item then return false end

    local def = GetItemDefinition(item.name)
    if not def or not def.equipSlot or not EquipmentSlots[def.equipSlot] then
        return false
    end

    local eqSlot = def.equipSlot
    local currentlyWorn = pState.equipment[eqSlot]

    local simulatedEq = table.clone(pState.equipment or {})
    local newWorn = table.clone(item)
    newWorn.metadata = table.clone(item.metadata or {})
    newWorn.slot = eqSlot
    newWorn.count = 1
    simulatedEq[eqSlot] = newWorn

    local newMaxW = InvServer.CalculateMaxWeight(src, simulatedEq)
    local movingOutWeight = ((item.count or 1) <= 1) and (item.weight or 0) or 0
    local comingInWeight = (currentlyWorn and ((item.count or 1) <= 1)) and (currentlyWorn.weight or 0) or 0
    local projectedInvWeight = InvServer.CalculateCurrentWeight(pState.inventory) - movingOutWeight + comingInWeight

    if projectedInvWeight > newMaxW then
        Core:Notify(src, 'Troppo peso trasportato per cambiare questo zaino/abito!', 'error')
        return false
    end

    if (item.count or 1) > 1 then
        if currentlyWorn then
            local freeKey = nil
            local maxSlots = InvServer.GetBaseMaxSlots()
            local hotbarEnd = InvServer.GetHotbarSlots()
            for s = (hotbarEnd + 1), maxSlots do
                if not pState.inventory[tostring(s)] then freeKey = tostring(s) break end
            end
            if not freeKey then
                for s = 1, hotbarEnd do
                    if not pState.inventory[tostring(s)] then freeKey = tostring(s) break end
                end
            end
            if not freeKey then
                Core:Notify(src, 'Nessuno slot libero nello zaino per sostituire l\'oggetto equipaggiato!', 'error')
                return false
            end
            if (InvServer.CalculateCurrentWeight(pState.inventory) + (currentlyWorn.weight or 0)) > newMaxW then
                Core:Notify(src, 'Troppo peso nello zaino per sostituire questo oggetto!', 'error')
                return false
            end
            currentlyWorn.slot = tonumber(freeKey)
            pState.inventory[freeKey] = currentlyWorn
        end
        item.count = item.count - 1
    else
        if currentlyWorn then
            currentlyWorn.slot = tonumber(invSlotNum)
            pState.inventory[key] = currentlyWorn
        else
            pState.inventory[key] = nil
        end
    end

    pState.equipment[eqSlot] = newWorn
    InvServer.SyncToCoreAndClient(src)
    Core:Notify(src, ('Indossato: %s'):format(newWorn.label), 'success', 2200)
    return true
end

function InvServer.QuickUnequipSlot(src, eqSlot)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or not EquipmentSlots[eqSlot] then return false end
    local worn = pState.equipment[eqSlot]
    if not worn then return false end

    local maxSlots = InvServer.GetBaseMaxSlots()
    local hotbarEnd = InvServer.GetHotbarSlots()
    local targetSlot = nil
    for s = (hotbarEnd + 1), maxSlots do
        if not pState.inventory[tostring(s)] then targetSlot = s break end
    end
    if not targetSlot then
        for s = 1, hotbarEnd do
            if not pState.inventory[tostring(s)] then targetSlot = s break end
        end
    end

    if not targetSlot then
        Core:Notify(src, 'Nessuno slot libero nello zaino per riporre questo abito!', 'error')
        return false
    end

    local simulatedEq = table.clone(pState.equipment or {})
    simulatedEq[eqSlot] = nil
    local newMaxW = InvServer.CalculateMaxWeight(src, simulatedEq)
    local projectedWeight = InvServer.CalculateCurrentWeight(pState.inventory) + (worn.weight or 0)

    if projectedWeight > newMaxW then
        Core:Notify(src, 'Svuota prima lo zaino: stai trasportando troppo peso per toglierlo!', 'error')
        return false
    end

    pState.equipment[eqSlot] = nil
    worn.slot = targetSlot
    pState.inventory[tostring(targetSlot)] = worn
    InvServer.SyncToCoreAndClient(src)
    Core:Notify(src, ('Rimosso: %s'):format(worn.label), 'inform', 2000)
    return true
end

lib.callback.register('arcane_inventory:openBackpackStash', function(src, data)
    local okAccess, accessErr = ValidateContainerAccess(src, 'player', 'open')
    if not okAccess then
        if accessErr then Core:Notify(src, accessErr, 'error') end
        return nil
    end
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(data) ~= 'table' then return nil end
    local info = Core:GetPlayerInfo(src)

    local targetItem = nil
    if data.fromContainer == 'equipment' and data.slot == 'back' then
        targetItem = pState.equipment and pState.equipment['back'] or nil
    elseif data.fromContainer == 'player' and tonumber(data.slot) then
        targetItem = pState.inventory[tostring(math.floor(tonumber(data.slot)))]
    end

    if not targetItem then
        Core:Notify(src, 'Devi prima possedere o indossare questo zaino per aprirlo!', 'error')
        return nil
    end

    local def = GetItemDefinition(targetItem.name)
    if not def or not def.bagStash then return nil end

    targetItem.metadata = targetItem.metadata or {}
    if not targetItem.metadata.bagStashId then
        targetItem.metadata.bagStashId = ('stash_bag_%06X%04X'):format(os.time() % 0xFFFFFF, math.random(0x1000, 0xFFFF))
        InvServer.SyncToCoreAndClient(src)
    end

    local bagId = targetItem.metadata.bagStashId
    local shortCode = bagId:sub(-6)
    local st = EnsurePersistentStash(
        bagId,
        ('Zaino: %s [#%s]'):format(targetItem.label or def.label, shortCode),
        def.bagStash.slots or 12,
        def.bagStash.maxWeight or 15000,
        info and info.identifier or nil
    )

    return {
        ok = true,
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, st.id),
        internalStash = InvServer.BuildInternalStashPayload(src, st.id)
    }
end)

lib.callback.register('arcane_inventory:openKeyringStash', function(src)
    local okAccess, accessErr = ValidateContainerAccess(src, 'player', 'open')
    if not okAccess then
        if accessErr then Core:Notify(src, accessErr, 'error') end
        return nil
    end
    local st = InvServer.GetPlayerKeyringStash(src)
    if not st then return nil end
    return {
        ok = true,
        player = InvServer.GetFullClientPayload(src),
        internalStash = InvServer.BuildInternalStashPayload(src, st.id)
    }
end)

lib.callback.register('arcane_inventory:openAmmoPouchStash', function(src, data)
    local okAccess, accessErr = ValidateContainerAccess(src, 'player', 'open')
    if not okAccess then
        if accessErr then Core:Notify(src, accessErr, 'error') end
        return nil
    end
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(data) ~= 'table' then return nil end
    local info = Core:GetPlayerInfo(src)

    local targetItem = nil
    if data.fromContainer == 'equipment' and data.slot == 'ammo' then
        targetItem = pState.equipment and pState.equipment['ammo'] or nil
    elseif data.fromContainer == 'player' and tonumber(data.slot) then
        targetItem = pState.inventory[tostring(math.floor(tonumber(data.slot)))]
    end

    if not targetItem then
        Core:Notify(src, 'Devi prima possedere o indossare un Borsello / Giberna per aprirlo!', 'error')
        return nil
    end

    local def = GetItemDefinition(targetItem.name)
    if not def or not def.ammoStash then return nil end

    targetItem.metadata = targetItem.metadata or {}
    if not targetItem.metadata.ammoStashId then
        targetItem.metadata.ammoStashId = ('stash_ammo_%06X%04X'):format(os.time() % 0xFFFFFF, math.random(0x1000, 0xFFFF))
        InvServer.SyncToCoreAndClient(src)
    end

    local ammoId = targetItem.metadata.ammoStashId
    local shortCode = ammoId:sub(-6)
    local st = EnsurePersistentStash(
        ammoId,
        ('%s [#%s]'):format(targetItem.label or def.label, shortCode),
        def.ammoStash.slots or 6,
        def.ammoStash.maxWeight or 6000,
        info and info.identifier or nil
    )

    return {
        ok = true,
        player = InvServer.GetFullClientPayload(src),
        internalStash = InvServer.BuildInternalStashPayload(src, st.id)
    }
end)
