function GetTotalWeaponAmmo(src, ammoItem)
    if not ammoItem then return 0 end
    local total = GetItemCount(src, ammoItem)
    local ammoStash = InvServer.GetWornAmmoStash(src)
    if ammoStash and type(ammoStash.items) == 'table' then
        for _, it in pairs(ammoStash.items) do
            if type(it) == 'table' and it.name == ammoItem then
                total = total + (tonumber(it.count) or 0)
            end
        end
    end
    local bagStash = InvServer.GetWornBagStash(src)
    if bagStash and type(bagStash.items) == 'table' then
        for _, it in pairs(bagStash.items) do
            if type(it) == 'table' and it.name == ammoItem then
                total = total + (tonumber(it.count) or 0)
            end
        end
    end
    return total
end

function InvServer.BuildAmmoTotals(src)
    local map = {}
    for _, ammoName in ipairs(AmmoTypesList) do
        map[ammoName] = GetTotalWeaponAmmo(src, ammoName)
    end
    return map
end

function InvServer.ConsumeWeaponAmmoAcrossAll(src, ammoItem, shots)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or not ammoItem then return 0 end
    local remaining = math.max(0, math.floor(tonumber(shots) or 0))
    if remaining <= 0 then return GetTotalWeaponAmmo(src, ammoItem) end

    local maxSlots = InvServer.GetBaseMaxSlots()
    local hotbarLimit = InvServer.GetHotbarSlots()
    local changedInv = false

    local ammoStash = InvServer.GetWornAmmoStash(src)
    if ammoStash and type(ammoStash.items) == 'table' then
        local changedPouch = false
        for s = (ammoStash.maxSlots or 12), 1, -1 do
            if remaining <= 0 then break end
            local key = tostring(s)
            local it = ammoStash.items[key]
            if it and it.name == ammoItem and (tonumber(it.count) or 0) > 0 then
                local take = math.min(remaining, tonumber(it.count) or 0)
                it.count = (tonumber(it.count) or 0) - take
                remaining = remaining - take
                changedPouch = true
                if it.count <= 0 then
                    ammoStash.items[key] = nil
                end
            end
        end
        if changedPouch then
            InvDB.SaveStash(ammoStash)
        end
    end

    for s = maxSlots, (hotbarLimit + 1), -1 do
        if remaining <= 0 then break end
        local key = tostring(s)
        local it = pState.inventory[key]
        if it and it.name == ammoItem and (tonumber(it.count) or 0) > 0 then
            local take = math.min(remaining, tonumber(it.count) or 0)
            it.count = (tonumber(it.count) or 0) - take
            remaining = remaining - take
            changedInv = true
            if it.count <= 0 then
                pState.inventory[key] = nil
            end
        end
    end

    if remaining > 0 then
        local bagStash = InvServer.GetWornBagStash(src)
        if bagStash and type(bagStash.items) == 'table' then
            local changedBag = false
            for s = (bagStash.maxSlots or maxSlots), 1, -1 do
                if remaining <= 0 then break end
                local key = tostring(s)
                local it = bagStash.items[key]
                if it and it.name == ammoItem and (tonumber(it.count) or 0) > 0 then
                    local take = math.min(remaining, tonumber(it.count) or 0)
                    it.count = (tonumber(it.count) or 0) - take
                    remaining = remaining - take
                    changedBag = true
                    if it.count <= 0 then
                        bagStash.items[key] = nil
                    end
                end
            end
            if changedBag then
                InvDB.SaveStash(bagStash)
            end
        end
    end

    if remaining > 0 then
        for s = hotbarLimit, 1, -1 do
            if remaining <= 0 then break end
            local key = tostring(s)
            local it = pState.inventory[key]
            if it and it.name == ammoItem and (tonumber(it.count) or 0) > 0 then
                local take = math.min(remaining, tonumber(it.count) or 0)
                it.count = (tonumber(it.count) or 0) - take
                remaining = remaining - take
                changedInv = true
                if it.count <= 0 then
                    pState.inventory[key] = nil
                end
            end
        end
    end

    local consumed = math.max(0, math.floor(tonumber(shots) or 0) - remaining)
    if consumed > 0 or changedInv then
        InvServer.SyncToCoreAndClient(src)
        TriggerEvent('arcane:server:inventoryChanged', src, 'remove', ammoItem, consumed)
    end

    return GetTotalWeaponAmmo(src, ammoItem)
end

lib.callback.register('arcane_inventory:consumeWeaponAmmo', function(src, weaponName, shotsFired)
    local def = GetItemDefinition(weaponName)
    if def and def.ammoItem and tonumber(shotsFired) and tonumber(shotsFired) > 0 then
        return InvServer.ConsumeWeaponAmmoAcrossAll(src, def.ammoItem, shotsFired)
    end
    return def and def.ammoItem and GetTotalWeaponAmmo(src, def.ammoItem) or 0
end)

RegisterNetEvent('arcane_inventory:server:consumeWeaponAmmo', function(weaponName, shotsFired)
    local src = source
    local def = GetItemDefinition(weaponName)
    if def and def.ammoItem and tonumber(shotsFired) and tonumber(shotsFired) > 0 then
        InvServer.ConsumeWeaponAmmoAcrossAll(src, def.ammoItem, shotsFired)
    end
end)
