local dropCounter = 1000

function InvServer.NextDropId()
    dropCounter = dropCounter + 1
    return ('drop_%d'):format(dropCounter)
end

function GetPublicDrops()
    local list = {}
    for id, d in pairs(Drops) do
        if type(d.items) == 'table' and next(d.items) ~= nil then
            list[id] = { id = id, label = d.label, coords = d.coords }
        end
    end
    return list
end

function InvServer.CleanupDropIfEmpty(dropId)
    local d = Drops[dropId]
    if d and (type(d.items) ~= 'table' or next(d.items) == nil) then
        Drops[dropId] = nil
        TriggerClientEvent('arcane_inventory:client:syncDrops', -1, GetPublicDrops())
    end
end

function CreateDropFromItems(coords, itemsList, customLabel)
    local dropId = InvServer.NextDropId()
    local mapped = {}
    local slot = 1
    local hardCap = InvServer.GetLimit('MaxDropExpandedSlots', 60)

    for _, it in ipairs(itemsList or {}) do
        if slot > hardCap then break end
        if type(it) == 'table' and it.name then
            local def = GetItemDefinition(it.name)
            local qty = math.max(1, math.floor(tonumber(it.count) or 1))
            if def then
                if def.stack == false and qty > 1 then
                    for _ = 1, qty do
                        if slot > hardCap then break end
                        mapped[tostring(slot)] = InvServer.MakeSlotItem(def, slot, 1, it.metadata)
                        slot = slot + 1
                    end
                else
                    mapped[tostring(slot)] = InvServer.MakeSlotItem(def, slot, qty, it.metadata)
                    slot = slot + 1
                end
            end
        end
    end

    local totalSlots = math.max(InvConfig.DropMaxSlots or 25, slot - 1)
    local totalWeight = math.max(InvConfig.DropMaxWeight or 60000, InvServer.CalculateCurrentWeight(mapped))

    Drops[dropId] = {
        id = dropId,
        type = 'drop',
        label = customLabel or 'Bottino a Terra',
        coords = { x = coords.x, y = coords.y, z = coords.z },
        maxSlots = totalSlots,
        maxWeight = totalWeight,
        items = mapped,
        createdAt = os.time()
    }

    TriggerClientEvent('arcane_inventory:client:syncDrops', -1, GetPublicDrops())
    return dropId
end

function InvServer.AddOrMergeToNearbyGroundDrop(src, itemDef, count, metadata)
    local ped = GetPlayerPed(src)
    local pCoords = GetEntityCoords(ped)
    local nearDrop = nil
    local nearDist = 1.9

    for _, d in pairs(Drops) do
        if d and d.coords then
            local dist = #(pCoords - vec3(d.coords.x, d.coords.y, d.coords.z))
            if dist <= nearDist then
                nearDist = dist
                nearDrop = d
            end
        end
    end

    count = math.max(1, math.floor(tonumber(count) or 1))
    local addedWeight = (itemDef.weight or 0) * count

    if nearDrop and (InvServer.CalculateCurrentWeight(nearDrop.items) + addedWeight) <= (nearDrop.maxWeight or InvConfig.DropMaxWeight or 60000) then
        local capSlots = nearDrop.maxSlots or InvConfig.DropMaxSlots or 25
        local probe = { name = itemDef.name, stack = itemDef.stack ~= false, metadata = metadata }

        if itemDef.stack ~= false then
            for s = 1, capSlots do
                local ex = nearDrop.items[tostring(s)]
                if ex and CanStackItems(ex, probe, itemDef) then
                    ex.count = (tonumber(ex.count) or 1) + count
                    TriggerClientEvent('arcane_inventory:client:syncDrops', -1, GetPublicDrops())
                    return nearDrop.id
                end
            end
            for s = 1, capSlots do
                local key = tostring(s)
                if not nearDrop.items[key] then
                    nearDrop.items[key] = InvServer.MakeSlotItem(itemDef, s, count, metadata)
                    TriggerClientEvent('arcane_inventory:client:syncDrops', -1, GetPublicDrops())
                    return nearDrop.id
                end
            end
        else
            local freeSlots = {}
            for s = 1, capSlots do
                if not nearDrop.items[tostring(s)] then
                    freeSlots[#freeSlots + 1] = s
                    if #freeSlots >= count then break end
                end
            end
            if #freeSlots >= count then
                for i = 1, count do
                    local s = freeSlots[i]
                    nearDrop.items[tostring(s)] = InvServer.MakeSlotItem(itemDef, s, 1, metadata)
                end
                TriggerClientEvent('arcane_inventory:client:syncDrops', -1, GetPublicDrops())
                return nearDrop.id
            end
        end
    end

    return CreateDropFromItems(
        { x = pCoords.x, y = pCoords.y, z = pCoords.z },
        { { name = itemDef.name, count = count, metadata = metadata } },
        (metadata and metadata.label) or itemDef.label
    )
end

function RegisterLootContainer(containerId, label, itemsList, maxSlots, maxWeight, ttlSeconds, optCoords)
    if type(containerId) ~= 'string' or containerId == '' then return nil end
    if containerId:sub(1, 5) ~= 'loot_' then
        containerId = 'loot_' .. containerId
    end

    local capSlots = tonumber(maxSlots) or 20
    local mapped = {}
    local slot = 1

    for _, it in ipairs(itemsList or {}) do
        if slot > capSlots then break end
        if type(it) == 'table' and it.name then
            local def = GetItemDefinition(it.name)
            local qty = math.max(1, math.floor(tonumber(it.count) or 1))
            if def then
                if def.stack == false and qty > 1 then
                    for _ = 1, qty do
                        if slot > capSlots then break end
                        mapped[tostring(slot)] = InvServer.MakeSlotItem(def, slot, 1, it.metadata)
                        slot = slot + 1
                    end
                else
                    mapped[tostring(slot)] = InvServer.MakeSlotItem(def, slot, qty, it.metadata)
                    slot = slot + 1
                end
            end
        end
    end

    LootContainers[containerId] = {
        id = containerId,
        type = 'loot',
        label = label or 'Contenitore Ispezionato',
        maxSlots = math.max(capSlots, slot - 1),
        maxWeight = tonumber(maxWeight) or 65000,
        items = mapped,
        coords = (type(optCoords) == 'table' or type(optCoords) == 'vector3') and { x = optCoords.x, y = optCoords.y, z = optCoords.z } or nil,
        expiresAt = os.time() + (tonumber(ttlSeconds) or 900)
    }

    return containerId
end

function GetLootContainerStatus(containerId)
    if type(containerId) ~= 'string' then return nil end
    if containerId:sub(1, 5) ~= 'loot_' then containerId = 'loot_' .. containerId end
    local c = LootContainers[containerId]
    if not c then return nil end
    if c.expiresAt and os.time() >= c.expiresAt then
        LootContainers[containerId] = nil
        return nil
    end
    return {
        id = c.id,
        label = c.label,
        isEmpty = next(c.items) == nil,
        expiresAt = c.expiresAt
    }
end

CreateThread(function()
    while true do
        Wait(60000)
        local now = os.time()
        local changed = false
        local despawnSec = tonumber(InvConfig.DropDespawnSeconds) or 1800
        for id, d in pairs(Drops) do
            if (now - (d.createdAt or now)) > despawnSec then
                Drops[id] = nil
                changed = true
            end
        end
        if changed then
            TriggerClientEvent('arcane_inventory:client:syncDrops', -1, GetPublicDrops())
        end
        for lId, lc in pairs(LootContainers) do
            if lc.expiresAt and now >= lc.expiresAt then
                LootContainers[lId] = nil
            end
        end
    end
end)
