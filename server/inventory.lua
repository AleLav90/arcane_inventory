local Core = InvServer.Core

function InvServer.BuildStarterInventory()
    local inv = {}
    local slot = 1
    local maxSlots = InvServer.GetBaseMaxSlots()
    for _, entry in ipairs(InvConfig.StarterItems or {}) do
        local def = GetItemDefinition(entry.name)
        if def and slot <= maxSlots then
            local count = math.max(1, math.floor(tonumber(entry.count) or 1))
            if def.stack == false then
                for _ = 1, count do
                    if slot > maxSlots then break end
                    inv[tostring(slot)] = InvServer.MakeSlotItem(def, slot, 1, { durability = 100 })
                    slot = slot + 1
                end
            else
                inv[tostring(slot)] = InvServer.MakeSlotItem(def, slot, count, { durability = 100 })
                slot = slot + 1
            end
        end
    end
    return inv
end

function InvServer.BuildStarterEquipment()
    local eq = {}
    for slotName, itemName in pairs(InvConfig.StarterEquipment or {}) do
        local def = GetItemDefinition(itemName)
        if def and def.equipSlot == slotName then
            eq[slotName] = InvServer.MakeSlotItem(def, slotName, 1, { durability = 100 })
        end
    end
    return eq
end

function InvServer.EnsurePlayerLoaded(src)
    src = tonumber(src)
    if not src or src <= 0 then return nil end

    if InvPlayers[src] then
        if not InvBridge then
            return InvPlayers[src]
        end
        local snapCheck = Core:GetSurvivorSnapshot(src)
        if not snapCheck or not snapCheck.identifier or InvPlayers[src].identifier == snapCheck.identifier then
            return InvPlayers[src]
        end
    end

    local snap = Core:GetSurvivorSnapshot(src)
    if not snap then return nil end

    InvPlayers[src] = {
        source = src,
        identifier = snap.identifier or nil,
        inventory = InvServer.SanitizeItems(snap.inventory, InvServer.GetBaseMaxSlots()),
        equipment = InvServer.SanitizeEquipment(snap.equipment)
    }
    return InvPlayers[src]
end

function InvServer.BuildDismantlePreviewForItem(itemName)
    local recipe = GetDismantleRecipe and GetDismantleRecipe(itemName) or nil
    if not recipe then return nil end
    local out = {}
    for _, entry in ipairs(recipe) do
        local rDef = GetItemDefinition(entry.item)
        out[#out + 1] = {
            name = entry.item,
            label = (rDef and rDef.label) or entry.item,
            icon = (rDef and rDef.icon) or '🔩',
            count = entry.count or 1
        }
    end
    return out
end

function InvServer.AnnotateUsableFlags(invMap)
    if type(invMap) ~= 'table' then return end
    for _, item in pairs(invMap) do
        if type(item) == 'table' and item.name then
            local def = GetItemDefinition(item.name)
            if def and def.isCurrencyToken and def.currencyAccount then
                item.usable = false
                item.isCurrencyToken = true
                item.currencyAccount = def.currencyAccount
                item.customBadge = InvServer.FormatCurrencyValue(def.currencyAccount, item.count or 1)
            else
                item.usable = (UsableItems[item.name] ~= nil)
                    or (def ~= nil and (
                        UsableItems[def.name] ~= nil
                        or def.equipSlot ~= nil
                        or def.effects ~= nil
                        or def.weapon == true
                        or def.category == 'ammo'
                        or def.name == 'duct_tape'
                    ))
            end
            item.dismantlePreview = InvServer.BuildDismantlePreviewForItem(item.name)
            item.canRepair = (def ~= nil and InvServer.IsItemRepairable and InvServer.IsItemRepairable(def)) or false
            if def and def.armorBonus then
                item.armorBonus = def.armorBonus
            end
            if item.weapon and InvServer.BuildWeaponAttachmentSlotsInfo then
                item.attachmentSlots = InvServer.BuildWeaponAttachmentSlotsInfo(item)
            end
        end
    end
end

function InvServer.SyncToCoreAndClient(src)
    local pState = InvPlayers[src]
    if not pState then return end

    InvServer.AnnotateUsableFlags(pState.inventory)
    InvServer.AnnotateUsableFlags(pState.equipment)

    local curW = InvServer.CalculateCurrentWeight(pState.inventory)
    local maxW = InvServer.CalculateMaxWeight(src)
    local updatedSnap = Core:SyncInventoryFromExternal(src, pState.inventory, pState.equipment, maxW, curW)

    if updatedSnap then
        -- Without arcane_core, publish the same gear used by the world and the 3D preview.
        if InvBridge and InvBridge.Framework ~= 'arcane' then
            local gear, seen = { weapons = {}, equipment = {} }, {}
            for k, item in pairs(pState.equipment) do gear.equipment[k] = item.name end
            for _, item in pairs(pState.inventory) do
                if item.weapon and not seen[item.name] then
                    seen[item.name] = true
                    gear.weapons[#gear.weapons + 1] = item.name
                end
            end
            Player(src).state:set('arcane:visualGear', gear, true)
        end
        updatedSnap.accounts = type(updatedSnap.accounts) == 'table' and updatedSnap.accounts or {}
        for _, accKey in ipairs(InvServer.GetOrderedCurrencyKeys()) do
            if updatedSnap.accounts[accKey] == nil then
                updatedSnap.accounts[accKey] = InvServer.GetAccountBalance(src, accKey)
            end
        end
        updatedSnap.currenciesMeta = InvServer.BuildClientCurrenciesMeta(updatedSnap)
        updatedSnap.ammoTotals = InvServer.BuildAmmoTotals and InvServer.BuildAmmoTotals(src) or {}
        updatedSnap.keyring = InvServer.BuildKeyringSummary(src)
        TriggerClientEvent('arcane_inventory:client:syncPlayer', src, updatedSnap)
    end
end

function InvServer.GetFullClientPayload(src)
    InvServer.EnsurePlayerLoaded(src)
    local snap = Core:GetSurvivorSnapshot(src)
    if not snap then return nil end
    local pState = InvPlayers[src]
    if not pState then return nil end

    InvServer.AnnotateUsableFlags(pState.inventory)
    InvServer.AnnotateUsableFlags(pState.equipment)
    snap.inventory = pState.inventory
    snap.equipment = pState.equipment
    snap.maxSlots = InvServer.GetBaseMaxSlots()
    snap.maxWeight = InvServer.CalculateMaxWeight(src)
    snap.weight = InvServer.CalculateCurrentWeight(pState.inventory)
    snap.ammoTotals = InvServer.BuildAmmoTotals and InvServer.BuildAmmoTotals(src) or {}
    snap.keyring = InvServer.BuildKeyringSummary(src)
    if InvBridge and Core.GetUIFeatures then
        snap.uiFeatures = Core:GetUIFeatures()
    end
    snap.accounts = type(snap.accounts) == 'table' and snap.accounts or {}
    for _, accKey in ipairs(InvServer.GetOrderedCurrencyKeys()) do
        if snap.accounts[accKey] == nil then
            snap.accounts[accKey] = InvServer.GetAccountBalance(src, accKey)
        end
    end
    snap.currenciesMeta = InvServer.BuildClientCurrenciesMeta(snap)
    if InvServer.EnsurePlayerUILayoutLoaded then
        snap.uiLayout = InvServer.EnsurePlayerUILayoutLoaded(src, pState, snap)
    end
    return snap
end

function GetItemCount(src, itemName)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or not itemName then return 0 end
    local def = GetItemDefinition(itemName)
    local target = def and def.name or itemName
    local total = 0
    for _, item in pairs(pState.inventory) do
        if type(item) == 'table' and item.name == target then
            total = total + (tonumber(item.count) or 0)
        end
    end
    for slotKeyName in pairs(UtilityEquipSlots) do
        local eq = pState.equipment and pState.equipment[slotKeyName]
        if type(eq) == 'table' and eq.name == target then
            total = total + (tonumber(eq.count) or 1)
        end
    end
    return total
end

function GetItemByName(src, itemName)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or not itemName then return nil end
    local def = GetItemDefinition(itemName)
    local target = def and def.name or itemName
    local maxSlots = InvServer.GetBaseMaxSlots()
    for s = 1, maxSlots do
        local item = pState.inventory[tostring(s)]
        if item and item.name == target then
            return item
        end
    end
    for _, slotKeyName in ipairs(UtilityEquipSlotOrder) do
        local eq = pState.equipment and pState.equipment[slotKeyName]
        if eq and eq.name == target then
            return eq
        end
    end
    return nil
end

function GetItemBySlot(src, slot)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return nil end
    if type(slot) == 'string' and EquipmentSlots[slot] then
        return pState.equipment and pState.equipment[slot] or nil
    end
    return pState.inventory[tostring(slot)] or pState.inventory[tonumber(slot)]
end

function CanCarryItem(src, itemName, count, metadata)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return false end
    count = math.max(1, math.floor(tonumber(count) or 1))
    local def = GetItemDefinition(itemName)
    if not def then return false end
    if InvServer.GetCurrencyAccountForItemName(def.name) then
        return true
    end

    local addedWeight = (def.weight or 0) * count
    if (InvServer.CalculateCurrentWeight(pState.inventory) + addedWeight) > InvServer.CalculateMaxWeight(src) then
        return false
    end

    local maxSlots = InvServer.GetBaseMaxSlots()
    local probe = { name = def.name, stack = def.stack ~= false, metadata = metadata }

    if def.stack ~= false then
        for s = 1, maxSlots do
            local existing = pState.inventory[tostring(s)]
            if existing and CanStackItems(existing, probe, def) then
                return true
            end
        end
    end

    local neededSlots = (def.stack ~= false) and 1 or count
    local freeSlots = 0
    for s = 1, maxSlots do
        if not pState.inventory[tostring(s)] then
            freeSlots = freeSlots + 1
            if freeSlots >= neededSlots then
                return true
            end
        end
    end
    return false
end

function AddItem(src, itemName, count, metadata, preferredSlot, opts)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return false, 'not_loaded' end
    count = math.floor(tonumber(count) or 1)
    if count <= 0 then return false, 'invalid_count' end

    local def = GetItemDefinition(itemName)
    if not def then return false, 'unknown_item' end

    local currAcc = InvServer.GetCurrencyAccountForItemName(def.name)
    if currAcc then
        if not InvServer.AddAccountBalance(src, currAcc, count, 'Raccolta valuta') then
            return false, 'currency_credit_failed'
        end
        local skipSyncCurr = type(opts) == 'table' and opts.skipSync == true
        if not skipSyncCurr then
            InvServer.SyncToCoreAndClient(src)
        end
        return true
    end

    if not CanCarryItem(src, def.name, count, metadata) then
        return false, 'overweight_or_full'
    end

    local skipSync = type(opts) == 'table' and opts.skipSync == true
    local maxSlots = InvServer.GetBaseMaxSlots()
    local probe = { name = def.name, stack = def.stack ~= false, metadata = metadata }

    local function finalizeAdd(addedQty)
        if not skipSync then
            InvServer.SyncToCoreAndClient(src)
        end
        TriggerEvent('arcane:server:inventoryChanged', src, 'add', def.name, addedQty)
        return true
    end

    if preferredSlot then
        local sNum = math.floor(tonumber(preferredSlot) or 0)
        local key = tostring(sNum)
        if sNum >= 1 and sNum <= maxSlots then
            local existing = pState.inventory[key]
            if not existing then
                if def.stack ~= false or count == 1 then
                    pState.inventory[key] = InvServer.MakeSlotItem(def, sNum, count, metadata)
                    return finalizeAdd(count)
                end
            elseif CanStackItems(existing, probe, def) then
                existing.count = (tonumber(existing.count) or 0) + count
                return finalizeAdd(count)
            end
        end
    end

    if def.stack ~= false then
        for s = 1, maxSlots do
            local key = tostring(s)
            local existing = pState.inventory[key]
            if existing and CanStackItems(existing, probe, def) then
                existing.count = (tonumber(existing.count) or 0) + count
                return finalizeAdd(count)
            end
        end
        for s = 1, maxSlots do
            local key = tostring(s)
            if not pState.inventory[key] then
                pState.inventory[key] = InvServer.MakeSlotItem(def, s, count, metadata)
                return finalizeAdd(count)
            end
        end
    else
        local freeSlots = {}
        for s = 1, maxSlots do
            if not pState.inventory[tostring(s)] then
                freeSlots[#freeSlots + 1] = s
                if #freeSlots >= count then break end
            end
        end
        if #freeSlots < count then
            return false, 'no_slot'
        end
        for i = 1, count do
            local s = freeSlots[i]
            pState.inventory[tostring(s)] = InvServer.MakeSlotItem(def, s, 1, metadata)
        end
        return finalizeAdd(count)
    end

    return false, 'no_slot'
end

function AddItemsBatch(src, itemsList)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(itemsList) ~= 'table' then
        return 0, itemsList or {}
    end

    local addedEntries = 0
    local rejected = {}

    for i = 1, #itemsList do
        local entry = itemsList[i]
        if type(entry) == 'table' and entry.name then
            local qty = math.floor(tonumber(entry.count) or 1)
            if qty > 0 then
                local ok = AddItem(src, entry.name, qty, entry.metadata, entry.preferredSlot, { skipSync = true })
                if ok then
                    addedEntries = addedEntries + 1
                else
                    rejected[#rejected + 1] = entry
                end
            end
        end
    end

    if addedEntries > 0 then
        InvServer.SyncToCoreAndClient(src)
    end

    return addedEntries, rejected
end

function RemoveItem(src, itemName, count, specificSlot, opts)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return false end
    count = math.floor(tonumber(count) or 1)
    if count <= 0 then return false end

    local skipSync = type(opts) == 'table' and opts.skipSync == true
    local def = itemName and GetItemDefinition(itemName) or nil
    local target = (def and def.name) or itemName

    if specificSlot ~= nil then
        local key = InvServer.SlotKey(specificSlot)
        local isEq = EquipmentSlots[key] == true
        local containerMap = isEq and pState.equipment or pState.inventory
        local item = containerMap and containerMap[key] or nil
        if not item then return false end
        if target and item.name ~= target then return false end
        local curCount = tonumber(item.count) or 1
        if curCount < count then return false end

        local removedName = item.name
        local wasWeapon = item.weapon == true
        if curCount - count <= 0 then
            containerMap[key] = nil
        else
            item.count = curCount - count
        end

        if wasWeapon and GetItemCount(src, removedName) <= 0 then
            TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', src, removedName)
        end
        if not skipSync then
            InvServer.SyncToCoreAndClient(src)
        end
        TriggerEvent('arcane:server:inventoryChanged', src, 'remove', removedName, count)
        return true
    end

    if not target or GetItemCount(src, target) < count then
        return false
    end

    local maxSlots = InvServer.GetBaseMaxSlots()
    local hotbarLimit = InvServer.GetHotbarSlots()
    local remaining = count
    local touchedInv = {}
    local touchedEq = {}

    local function consumeInvSlot(s)
        local key = tostring(s)
        local item = pState.inventory[key]
        if item and item.name == target and (tonumber(item.count) or 0) > 0 then
            if touchedInv[key] == nil then
                touchedInv[key] = table.clone(item)
            end
            local cur = tonumber(item.count) or 0
            local take = math.min(remaining, cur)
            item.count = cur - take
            remaining = remaining - take
            if item.count <= 0 then
                pState.inventory[key] = nil
            end
        end
    end

    for s = maxSlots, (hotbarLimit + 1), -1 do
        if remaining <= 0 then break end
        consumeInvSlot(s)
    end

    for s = hotbarLimit, 1, -1 do
        if remaining <= 0 then break end
        consumeInvSlot(s)
    end

    if remaining > 0 and type(pState.equipment) == 'table' then
        for _, eqKey in ipairs(UtilityEquipSlotOrder) do
            if remaining <= 0 then break end
            local eqItem = pState.equipment[eqKey]
            if eqItem and eqItem.name == target and (tonumber(eqItem.count) or 1) > 0 then
                if touchedEq[eqKey] == nil then
                    touchedEq[eqKey] = table.clone(eqItem)
                end
                local cur = tonumber(eqItem.count) or 1
                local take = math.min(remaining, cur)
                remaining = remaining - take
                if cur - take <= 0 then
                    pState.equipment[eqKey] = nil
                else
                    eqItem.count = cur - take
                end
            end
        end
    end

    if remaining > 0 then
        for k, backup in pairs(touchedInv) do
            pState.inventory[k] = backup
        end
        for k, backup in pairs(touchedEq) do
            pState.equipment[k] = backup
        end
        return false
    end

    if def and def.weapon and GetItemCount(src, target) <= 0 then
        TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', src, target)
    end

    if not skipSync then
        InvServer.SyncToCoreAndClient(src)
    end
    TriggerEvent('arcane:server:inventoryChanged', src, 'remove', target, count)
    return true
end

function RemoveItems(src, list)
    if type(list) ~= 'table' then return false, {} end
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return false, list end

    local normalized = {}
    for rawName, rawCount in pairs(list) do
        local need = math.floor(tonumber(rawCount) or 0)
        if need > 0 then
            local def = GetItemDefinition(rawName)
            local canonical = (def and def.name) or rawName
            normalized[canonical] = (normalized[canonical] or 0) + need
        end
    end

    if next(normalized) == nil then
        return true, {}
    end

    local missing, ok = {}, true
    for name, need in pairs(normalized) do
        local have = GetItemCount(src, name)
        if have < need then
            ok = false
            missing[name] = need - have
        end
    end
    if not ok then
        return false, missing
    end

    local backupInv = table.clone(pState.inventory)
    local backupEq = table.clone(pState.equipment or {})

    for name, need in pairs(normalized) do
        local removedOk = RemoveItem(src, name, need, nil, { skipSync = true })
        if not removedOk then
            pState.inventory = backupInv
            pState.equipment = backupEq
            local nowHave = GetItemCount(src, name)
            return false, { [name] = math.max(1, need - nowHave) }
        end
    end

    InvServer.SyncToCoreAndClient(src)
    return true, {}
end

function ClearInventory(src, keepHotbar, skipEquipment)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return {} end

    local ds = InvConfig.DeathAndSearch or {}
    local deathMode = tostring(ds.DeathLootMode or 'tarkov'):lower()
    if skipEquipment == nil and deathMode == 'keep_all' then
        return {}
    end

    local dropped = {}
    local maxSlots = InvServer.GetBaseMaxSlots()
    local startSlot = keepHotbar and (InvServer.GetHotbarSlots() + 1) or 1

    for s = startSlot, maxSlots do
        local key = tostring(s)
        local item = pState.inventory[key]
        if item and not (InvConfig.ProtectedItems and InvConfig.ProtectedItems[item.name]) then
            local copy = table.clone(item)
            if type(copy.metadata) == 'table' then
                copy.metadata = table.clone(copy.metadata)
                copy.metadata.locked = nil
            end
            dropped[#dropped + 1] = copy
            pState.inventory[key] = nil
        end
    end

    if skipEquipment ~= true and deathMode == 'tarkov' and type(pState.equipment) == 'table' then
        for _, eqSlot in ipairs(TarkovEquipSlotOrder) do
            if InvServer.IsEquipSlotLootable(eqSlot) then
                local worn = pState.equipment[eqSlot]
                if worn and not (InvConfig.ProtectedItems and InvConfig.ProtectedItems[worn.name]) then
                    local starterName = (ds.RestoreStarterClothesOnDeath ~= false and InvConfig.StarterEquipment) and InvConfig.StarterEquipment[eqSlot] or nil
                    if not starterName or worn.name ~= starterName then
                        local copy = table.clone(worn)
                        if type(copy.metadata) == 'table' then
                            copy.metadata = table.clone(copy.metadata)
                            copy.metadata.locked = nil
                        end
                        dropped[#dropped + 1] = copy
                    end
                    pState.equipment[eqSlot] = nil
                end
            end
        end

        if ds.RestoreStarterClothesOnDeath ~= false and type(InvConfig.StarterEquipment) == 'table' then
            for eqSlot, itemName in pairs(InvConfig.StarterEquipment) do
                if not pState.equipment[eqSlot] then
                    local def = GetItemDefinition(itemName)
                    if def and def.equipSlot == eqSlot then
                        pState.equipment[eqSlot] = InvServer.MakeSlotItem(def, eqSlot, 1, { durability = 100 })
                    end
                end
            end
        end
    end

    if skipEquipment ~= true and deathMode ~= 'keep_all' then
        for _, accKey in ipairs(InvServer.GetOrderedCurrencyKeys()) do
            local cCfg = InvServer.GetCurrencyConfig(accKey)
            local pct = math.max(0, math.min(100, tonumber(cCfg and cCfg.dropOnDeathPct) or 0))
            if cCfg and pct > 0 and cCfg.tokenItem then
                local tokDef = GetItemDefinition(cCfg.tokenItem)
                local curBal = InvServer.GetAccountBalance(src, accKey)
                local dropAmt = math.floor((curBal * pct) / 100)
                if tokDef and dropAmt > 0 then
                    if InvServer.RemoveAccountBalance(src, accKey, dropAmt, 'Caduto alla morte') then
                        dropped[#dropped + 1] = InvServer.MakeSlotItem(tokDef, #dropped + 1, dropAmt, { durability = 100 })
                    end
                end
            end
        end
    end

    TriggerClientEvent('arcane_inventory:client:disarmAll', src)
    InvServer.SyncToCoreAndClient(src)
    return dropped
end

function DropPlayerLootOnDeath(src, customCoords, keepHotbar)
    src = tonumber(src)
    if not src then return nil end
    local ped = GetPlayerPed(src)
    local coords = customCoords or ((ped and ped > 0 and DoesEntityExist(ped)) and GetEntityCoords(ped) or nil)
    if not coords then return nil end

    local dropped = ClearInventory(src, keepHotbar == true, false)
    if dropped and #dropped > 0 then
        local label = ('Equipaggiamento Sopravvissuto Caduto [#%d]'):format(src)
        return CreateDropFromItems(coords, dropped, label)
    end
    return nil
end

function RegisterUsableItem(itemName, cb)
    local def = GetItemDefinition(itemName)
    local key = def and def.name or itemName
    UsableItems[key] = cb
    return true
end

function IsItemUsable(itemName)
    local def = GetItemDefinition(itemName)
    if UsableItems[itemName] or (def and UsableItems[def.name]) then return true end
    if def and (def.equipSlot or def.effects or def.weapon or def.category == 'ammo' or def.name == 'duct_tape') then return true end
    return false
end

function UseItem(src, slot)
    if not InvServer.IsPlayerAliveForInventory(src) then return false end
    if PlayerTradeMap[src] then
        Core:Notify(src, 'Non puoi usare oggetti durante uno scambio!', 'warning')
        return false
    end

    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return false end

    if type(slot) == 'string' and EquipmentSlots[slot] then
        return InvServer.QuickUnequipSlot(src, slot)
    end

    local key = InvServer.SlotKey(slot)
    local item = pState.inventory[key]
    if not item then return false end

    local def = GetItemDefinition(item.name)
    if not def then return false end

    if def.equipSlot and EquipmentSlots[def.equipSlot] then
        return InvServer.QuickEquipFromSlot(src, tonumber(slot))
    end

    if item.metadata and item.metadata.durability and item.metadata.durability <= 0 then
        if def.weapon then
            TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', src, def.name)
        end
        Core:Notify(src, ('Oggetto rotto o inutilizzabile: %s'):format(item.label), 'error')
        return false
    end

    if UsableItems[def.name] then
        UsableItems[def.name](src, item)
        return true
    end

    if def.category == 'ammo' then
        local totals = InvServer.BuildAmmoTotals and InvServer.BuildAmmoTotals(src) or {}
        TriggerClientEvent('arcane_inventory:client:useAmmoItem', src, def.name, totals)
        return true
    end

    if def.weapon then
        local ammoCount = (def.ammoItem and GetTotalWeaponAmmo) and GetTotalWeaponAmmo(src, def.ammoItem) or 0
        local attachments = (item.metadata and type(item.metadata.attachments) == 'table') and item.metadata.attachments or {}
        TriggerClientEvent('arcane_inventory:client:toggleWeapon', src, def.name, ammoCount, item.slot, attachments)
        if def.degrade and def.degrade > 0 then
            item.metadata.durability = math.max(0, (item.metadata.durability or 100) - def.degrade)
            InvServer.SyncToCoreAndClient(src)
        end
        return true
    end

    if def.name == 'duct_tape' then
        for _, eqSlot in ipairs({ 'body', 'head', 'feet', 'face', 'hands', 'legs', 'back' }) do
            local eqItem = pState.equipment and pState.equipment[eqSlot]
            if eqItem and eqItem.metadata and (tonumber(eqItem.metadata.durability) or 100) < 100 then
                local eqDef = GetItemDefinition(eqItem.name)
                if InvServer.IsItemRepairable and InvServer.IsItemRepairable(eqDef) then
                    local okRep, msg = InvServer.PerformTargetedRepair(src, eqItem, eqDef, { items = pState.inventory, type = 'player' }, key)
                    if okRep then
                        InvServer.SyncToCoreAndClient(src)
                        if msg then Core:Notify(src, msg, 'success', 3500) end
                        return true
                    end
                end
            end
        end
        for _, targetItem in pairs(pState.inventory) do
            if targetItem.slot ~= item.slot and targetItem.metadata and (tonumber(targetItem.metadata.durability) or 100) < 100 then
                local tDef = GetItemDefinition(targetItem.name)
                if InvServer.IsItemRepairable and InvServer.IsItemRepairable(tDef) then
                    local okRep, msg = InvServer.PerformTargetedRepair(src, targetItem, tDef, { items = pState.inventory, type = 'player' }, key)
                    if okRep then
                        InvServer.SyncToCoreAndClient(src)
                        if msg then Core:Notify(src, msg, 'success', 3500) end
                        return true
                    end
                end
            end
        end
        Core:Notify(src, 'Nessuna corazza, arma o attrezzo danneggiato da riparare.', 'inform')
        return false
    end

    if def.effects then
        local medLvl = Core:GetSkillLevel(src, 'medicine') or 0
        local medBonus = 1.0 + (medLvl * 0.10)
        local eff = def.effects

        if eff.revive_capable then
            local revived = lib.callback.await('arcane:client:tryUseReviveItem', src, def.name)
            if revived and revived > 0 then
                Core:RevivePlayer(revived, src)
                RemoveItem(src, def.name, 1, item.slot)
                Core:AddXP(src, 50, 'Rianimazione sopravvissuto')
                return true
            end
        end

        local played = lib.callback.await('arcane:client:playConsumeAnim', src, def.category, def.label)
        if not played then return false end

        if not RemoveItem(src, def.name, 1, item.slot) then
            return false
        end

        if eff.hunger then Core:AddVital(src, 'hunger', eff.hunger) end
        if eff.thirst then Core:AddVital(src, 'thirst', eff.thirst) end
        if eff.temperature then Core:AddVital(src, 'temperature', eff.temperature) end
        if eff.infection then
            local delta = eff.infection < 0 and (eff.infection * medBonus) or eff.infection
            Core:AddVital(src, 'infection', delta)
        end
        if eff.radiation then
            local delta = eff.radiation < 0 and (eff.radiation * medBonus) or eff.radiation
            Core:AddVital(src, 'radiation', delta)
        end
        if eff.bleeding then
            Core:AddVital(src, 'bleeding', eff.bleeding)
        end
        if eff.heal or eff.stamina_boost then
            local healAmount = math.floor((eff.heal or 0) * (def.category == 'medical' and medBonus or 1.0))
            TriggerClientEvent('arcane:client:applyDirectEffects', src, healAmount, eff.stamina_boost or 0)
        end

        Core:AddXP(src, 5, 'Sopravvivenza')
        return true
    end

    Core:Notify(src, ('"%s" non si usa direttamente dallo zaino.'):format(item.label or def.label), 'inform', 2500)
    return false
end

RegisterNetEvent('arcane_inventory:server:useSlot', function(slot)
    UseItem(source, slot)
end)
