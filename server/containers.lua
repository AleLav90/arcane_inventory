local Core = InvServer.Core

local function getHighestOccupiedSlot(itemsMap)
    local highest = 0
    if type(itemsMap) ~= 'table' then return 0 end
    for k, it in pairs(itemsMap) do
        local sNum = math.floor(tonumber(k) or tonumber(it and it.slot) or 0)
        if sNum > highest and type(it) == 'table' and (tonumber(it.count) or 0) > 0 then
            highest = sNum
        end
    end
    return highest
end

function PeekPersistentStash(stashId)
    if type(stashId) ~= 'string' or stashId == '' then return nil end
    if stashId:sub(1, 6) ~= 'stash_' then
        stashId = 'stash_' .. stashId
    end
    if Stashes[stashId] then
        return Stashes[stashId]
    end
    local loaded = InvDB.LoadExistingStash(stashId)
    if not loaded then return nil end
    local sanitizeCap = math.max(InvServer.GetLimit('MaxSanitizeSlots', 120), tonumber(loaded.maxSlots) or 30)
    loaded.items = InvServer.SanitizeItems(loaded.items, sanitizeCap)
    loaded.maxSlots = math.max(tonumber(loaded.maxSlots) or 30, getHighestOccupiedSlot(loaded.items))
    loaded.type = 'stash'
    Stashes[stashId] = loaded
    return loaded
end

function EnsurePersistentStash(stashId, label, maxSlots, maxWeight, owner)
    if type(stashId) ~= 'string' or stashId == '' then return nil end
    if stashId:sub(1, 6) ~= 'stash_' then
        stashId = 'stash_' .. stashId
    end

    local cached = Stashes[stashId]
    if cached then
        local changed = false
        if label and label ~= '' and label ~= 'Contenitore' and cached.label ~= label then
            cached.label = label
            changed = true
        end
        if maxSlots then
            local safeSlots = math.max(tonumber(maxSlots) or cached.maxSlots or 30, getHighestOccupiedSlot(cached.items))
            if safeSlots ~= cached.maxSlots then
                cached.maxSlots = safeSlots
                changed = true
            end
        end
        if maxWeight then
            local newW = tonumber(maxWeight) or cached.maxWeight
            if newW and newW ~= cached.maxWeight then
                cached.maxWeight = newW
                changed = true
            end
        end
        if owner and not cached.owner then
            cached.owner = owner
            changed = true
        end
        if changed then
            InvDB.SaveStash(cached)
        end
        return cached
    end

    local loaded = InvDB.LoadStash(stashId, label, maxSlots, maxWeight, owner)
    if label and label ~= '' and label ~= 'Contenitore' then
        loaded.label = label
    end
    local sanitizeCap = math.max(InvServer.GetLimit('MaxSanitizeSlots', 120), tonumber(loaded.maxSlots) or 30)
    loaded.items = InvServer.SanitizeItems(loaded.items, sanitizeCap)
    loaded.maxSlots = math.max(tonumber(loaded.maxSlots) or 30, getHighestOccupiedSlot(loaded.items))
    loaded.type = 'stash'
    Stashes[stashId] = loaded
    return loaded
end

function UpdateStashCapacity(stashId, label, maxSlots, maxWeight)
    if type(stashId) ~= 'string' or stashId == '' then return false end
    if stashId:sub(1, 6) ~= 'stash_' then stashId = 'stash_' .. stashId end
    local st = PeekPersistentStash(stashId)
    if not st then return false end
    if label and label ~= '' then st.label = label end
    if tonumber(maxSlots) then
        st.maxSlots = math.max(tonumber(maxSlots), getHighestOccupiedSlot(st.items))
    end
    if tonumber(maxWeight) then
        st.maxWeight = tonumber(maxWeight)
    end
    InvDB.SaveStash(st)
    return true
end

function GetVehicleTrunkCapacity(vehClass, modelOrHash)
    local vsCfg = InvConfig and InvConfig.VehicleStorage or {}
    if modelOrHash ~= nil and type(vsCfg.TrunkByModel) == 'table' then
        local asNum = tonumber(modelOrHash)
        if asNum then
            for modelKey, byModel in pairs(vsCfg.TrunkByModel) do
                if joaat(modelKey) == asNum and tonumber(byModel.slots) and tonumber(byModel.maxWeight) then
                    return {
                        slots = tonumber(byModel.slots),
                        maxWeight = tonumber(byModel.maxWeight)
                    }
                end
            end
        else
            local normModel = tostring(modelOrHash):lower():gsub('%s+', '')
            local byModel = vsCfg.TrunkByModel[normModel]
            if byModel and tonumber(byModel.slots) and tonumber(byModel.maxWeight) then
                return {
                    slots = tonumber(byModel.slots),
                    maxWeight = tonumber(byModel.maxWeight)
                }
            end
        end
    end

    local vClass = tonumber(vehClass)
    if vClass and type(vsCfg.TrunkByClass) == 'table' and vsCfg.TrunkByClass[vClass] then
        local byClass = vsCfg.TrunkByClass[vClass]
        return {
            slots = tonumber(byClass.slots) or 20,
            maxWeight = tonumber(byClass.maxWeight) or 45000
        }
    end

    local defTrunk = vsCfg.DefaultTrunk or { slots = 20, maxWeight = 45000 }
    return {
        slots = tonumber(defTrunk.slots) or 20,
        maxWeight = tonumber(defTrunk.maxWeight) or 45000
    }
end

function GetStashItems(stashId, fallbackLabel, fallbackSlots, fallbackWeight, owner)
    if type(stashId) ~= 'string' or stashId == '' then return {} end
    if stashId:sub(1, 6) ~= 'stash_' then stashId = 'stash_' .. stashId end

    local st = PeekPersistentStash(stashId)
    if not st and (fallbackLabel ~= nil or fallbackSlots ~= nil or fallbackWeight ~= nil) then
        st = EnsurePersistentStash(stashId, fallbackLabel or 'Zaino Alleato', fallbackSlots or 15, fallbackWeight or 25000, owner)
    end
    if not st or type(st.items) ~= 'table' then return {} end

    local copy = {}
    for k, it in pairs(st.items) do
        if type(it) == 'table' and it.name and (tonumber(it.count) or 0) > 0 then
            copy[k] = {
                slot = it.slot,
                name = it.name,
                label = it.label,
                count = tonumber(it.count) or 1,
                category = it.category,
                weapon = it.weapon == true,
                metadata = type(it.metadata) == 'table' and table.clone(it.metadata) or nil
            }
        end
    end
    return copy
end

function ConsumeStashItem(stashId, itemName, count)
    if type(stashId) ~= 'string' or stashId == '' or type(itemName) ~= 'string' then return false end
    if stashId:sub(1, 6) ~= 'stash_' then stashId = 'stash_' .. stashId end
    local def = GetItemDefinition(itemName)
    local target = (def and def.name) or itemName
    local need = math.max(1, math.floor(tonumber(count) or 1))
    local st = PeekPersistentStash(stashId)
    if not st or type(st.items) ~= 'table' then return false end

    local available = 0
    local matchingKeys = {}
    for k, it in pairs(st.items) do
        if type(it) == 'table' and it.name == target and (tonumber(it.count) or 0) > 0 then
            available = available + (tonumber(it.count) or 0)
            matchingKeys[#matchingKeys + 1] = k
        end
    end
    if available < need then return false end

    table.sort(matchingKeys, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
    local rem = need
    for _, k in ipairs(matchingKeys) do
        if rem <= 0 then break end
        local it = st.items[k]
        local take = math.min(rem, tonumber(it.count) or 0)
        it.count = (tonumber(it.count) or 0) - take
        rem = rem - take
        if it.count <= 0 then
            st.items[k] = nil
        end
    end

    InvDB.SaveStash(st)
    return true
end

function AddStashItem(stashId, itemName, count, label, maxSlots, maxWeight, owner, metadata)
    if type(stashId) ~= 'string' or stashId == '' or type(itemName) ~= 'string' then return false end
    if stashId:sub(1, 6) ~= 'stash_' then stashId = 'stash_' .. stashId end

    local def = GetItemDefinition(itemName)
    if not def then return false end

    local addCount = math.floor(tonumber(count) or 1)
    if addCount <= 0 then return false end

    local st = PeekPersistentStash(stashId)
    if not st then
        st = EnsurePersistentStash(stashId, label or 'Zaino Alleato', maxSlots or 15, maxWeight or 25000, owner)
    end
    if not st or type(st.items) ~= 'table' then return false end

    local capSlots = tonumber(st.maxSlots) or tonumber(maxSlots) or 15
    local capWeight = tonumber(st.maxWeight) or tonumber(maxWeight) or 25000
    local curWeight = InvServer.CalculateCurrentWeight(st.items)
    local addedWeight = (def.weight or 0) * addCount
    if (curWeight + addedWeight) > capWeight then
        return false
    end

    local itemMeta = type(metadata) == 'table' and metadata or { durability = 100 }
    local probe = { name = def.name, stack = def.stack ~= false, metadata = itemMeta }

    if def.stack ~= false then
        for s = 1, capSlots do
            local it = st.items[tostring(s)]
            if type(it) == 'table' and CanStackItems(it, probe, def) then
                it.count = (tonumber(it.count) or 0) + addCount
                InvDB.SaveStash(st)
                return true
            end
        end

        for s = 1, capSlots do
            local key = tostring(s)
            if not st.items[key] then
                st.items[key] = InvServer.MakeSlotItem(def, s, addCount, itemMeta)
                InvDB.SaveStash(st)
                return true
            end
        end
        return false
    end

    local freeSlots = {}
    for s = 1, capSlots do
        if not st.items[tostring(s)] then
            freeSlots[#freeSlots + 1] = s
            if #freeSlots >= addCount then break end
        end
    end

    if #freeSlots < addCount then
        return false
    end

    for i = 1, addCount do
        local s = freeSlots[i]
        st.items[tostring(s)] = InvServer.MakeSlotItem(def, s, 1, itemMeta)
    end

    InvDB.SaveStash(st)
    return true
end

function DeleteStash(stashId)
    if type(stashId) ~= 'string' or stashId == '' then return {} end
    if stashId:sub(1, 6) ~= 'stash_' then stashId = 'stash_' .. stashId end
    local items = {}
    local cached = Stashes[stashId]
    local stashItems = cached and cached.items or InvDB.DeleteStashFromDB(stashId)
    if cached then
        InvDB.DeleteStashFromDB(stashId)
        Stashes[stashId] = nil
    end
    StashRuntimeMeta[stashId] = nil
    for _, it in pairs(stashItems or {}) do
        if type(it) == 'table' and it.name and (tonumber(it.count) or 0) > 0 then
            items[#items + 1] = it
        end
    end
    return items
end

function OpenVehicleTrunk(src, plate, vehClass, modelName)
    local p = tostring(plate or ''):gsub('^%s*(.-)%s*$', '%1'):gsub('[^%w]', ''):upper()
    if p == '' or not CheckStashAccess(src, 'stash_trunk_' .. p) then return false end
    local resolvedModel = modelName
    if not resolvedModel then
        local spawnedVeh = InvServer.FindSpawnedVehicleByPlate(p)
        if spawnedVeh and DoesEntityExist(spawnedVeh) then
            resolvedModel = GetEntityModel(spawnedVeh)
        end
    end
    local cap = GetVehicleTrunkCapacity(vehClass, resolvedModel)
    local stashId = 'stash_trunk_' .. p
    EnsurePersistentStash(stashId, ('Bagagliaio Auto • Targa %s'):format(p), cap.slots, cap.maxWeight)
    TriggerClientEvent('arcane_inventory:client:openStash', tonumber(src), stashId)
    return true
end

function InvServer.GetContainerRef(src, containerId, opts)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return nil end

    if not containerId or containerId == 'player' then
        return {
            id = 'player',
            type = 'player',
            label = 'Zaino Personale',
            items = pState.inventory,
            maxSlots = InvServer.GetBaseMaxSlots(),
            maxWeight = InvServer.CalculateMaxWeight(src)
        }
    end

    if containerId == 'equipment' then
        return {
            id = 'equipment',
            type = 'equipment',
            label = 'Equipaggiamento Indossato',
            items = pState.equipment,
            maxSlots = 11,
            maxWeight = 999999
        }
    end

    containerId = tostring(containerId)

    if containerId:sub(1, 8) == 'psearch_' then
        if InvInternal and InvInternal.BuildLivePlayerSearchContainer then
            return InvInternal.BuildLivePlayerSearchContainer(src, containerId)
        end
        return nil
    end

    if containerId:sub(1, 5) == 'loot_' then
        local lc = LootContainers[containerId]
        if lc and (not lc.expiresAt or os.time() < lc.expiresAt) then
            return lc
        end
        if lc then LootContainers[containerId] = nil end
        return nil
    end

    if containerId:sub(1, 5) == 'drop_' then
        if not Drops[containerId] then
            if type(opts) == 'table' and opts.allowCreateDrop == false then
                return nil
            end
            local ped = GetPlayerPed(src)
            local coords = (ped and ped > 0 and DoesEntityExist(ped)) and GetEntityCoords(ped) or vec3(0.0, 0.0, 0.0)
            Drops[containerId] = {
                id = containerId,
                type = 'drop',
                label = 'Bottino a Terra',
                coords = { x = coords.x, y = coords.y, z = coords.z },
                maxSlots = InvConfig.DropMaxSlots or 25,
                maxWeight = InvConfig.DropMaxWeight or 60000,
                items = {},
                createdAt = os.time()
            }
        end
        return Drops[containerId]
    end

    if type(opts) == 'table' and opts.allowCreateStash == true then
        return EnsurePersistentStash(containerId)
    end
    return PeekPersistentStash(containerId)
end

function InvServer.BuildSecondaryPayload(src, activeSecondaryId)
    if activeSecondaryId == '__personal__' then
        return {
            id = InvServer.NextDropId(),
            label = 'A Terra (Trascina qui per gettare)',
            maxSlots = InvConfig.DropMaxSlots or 25,
            maxWeight = InvConfig.DropMaxWeight or 60000,
            weight = 0,
            items = {}
        }
    end

    if activeSecondaryId and tostring(activeSecondaryId):sub(1, 8) == 'psearch_' then
        local ps = InvServer.GetContainerRef(src, activeSecondaryId)
        if not ps then
            return InvServer.BuildSecondaryPayload(src, '__personal__')
        end
        InvServer.AnnotateUsableFlags(ps.items)
        return {
            id = ps.id,
            label = ps.label,
            maxSlots = ps.maxSlots,
            maxWeight = ps.maxWeight,
            weight = InvServer.CalculateCurrentWeight(ps.items),
            items = ps.items,
            isLoot = true,
            isPlayerSearch = true
        }
    end

    if activeSecondaryId and tostring(activeSecondaryId):sub(1, 5) == 'loot_' then
        local lc = InvServer.GetContainerRef(src, activeSecondaryId)
        if not lc then
            return InvServer.BuildSecondaryPayload(src, '__personal__')
        end
        InvServer.AnnotateUsableFlags(lc.items)
        return {
            id = lc.id,
            label = lc.label,
            maxSlots = lc.maxSlots,
            maxWeight = lc.maxWeight,
            weight = InvServer.CalculateCurrentWeight(lc.items),
            items = lc.items,
            isLoot = true
        }
    end

    if activeSecondaryId and tostring(activeSecondaryId):sub(1, 6) == 'stash_' then
        if CheckStashAccess(src, activeSecondaryId) then
            local st = InvServer.GetContainerRef(src, activeSecondaryId)
            if st then
                InvServer.AnnotateUsableFlags(st.items)
                local displayLabel = st.label
                if activeSecondaryId:sub(1, 12) == 'stash_trunk_' then
                    local platePart = activeSecondaryId:sub(13)
                    if platePart ~= '' then
                        displayLabel = ('Bagagliaio Auto • Targa %s'):format(platePart)
                        st.label = displayLabel
                    end
                elseif activeSecondaryId:sub(1, 15) == 'stash_glovebox_' then
                    local platePart = activeSecondaryId:sub(16)
                    if platePart ~= '' then
                        displayLabel = ('Portaoggetti Auto • Targa %s'):format(platePart)
                        st.label = displayLabel
                    end
                end
                return {
                    id = st.id,
                    label = displayLabel,
                    maxSlots = st.maxSlots,
                    maxWeight = st.maxWeight,
                    weight = InvServer.CalculateCurrentWeight(st.items),
                    items = st.items
                }
            end
        end
    end

    if activeSecondaryId and Drops[activeSecondaryId] and next(Drops[activeSecondaryId].items) ~= nil then
        local okDrop = ValidateContainerAccess(src, activeSecondaryId, 'read')
        if okDrop then
            local d = Drops[activeSecondaryId]
            InvServer.AnnotateUsableFlags(d.items)
            return {
                id = d.id,
                label = d.label,
                maxSlots = d.maxSlots,
                maxWeight = d.maxWeight,
                weight = InvServer.CalculateCurrentWeight(d.items),
                items = d.items
            }
        end
    end

    local ped = GetPlayerPed(src)
    local pCoords = (ped and ped > 0 and DoesEntityExist(ped)) and GetEntityCoords(ped) or nil
    local nearestId, nearestDist = nil, tonumber(InvConfig.DropInteractDistance) or 2.5
    if pCoords then
        for id, d in pairs(Drops) do
            if next(d.items) ~= nil and d.coords then
                local dist = #(pCoords - vec3(d.coords.x, d.coords.y, d.coords.z))
                if dist <= nearestDist then
                    nearestId = id
                    nearestDist = dist
                end
            end
        end
    end

    if nearestId then
        local d = Drops[nearestId]
        InvServer.AnnotateUsableFlags(d.items)
        return {
            id = d.id,
            label = d.label,
            maxSlots = d.maxSlots,
            maxWeight = d.maxWeight,
            weight = InvServer.CalculateCurrentWeight(d.items),
            items = d.items
        }
    end

    local freshId = (activeSecondaryId and tostring(activeSecondaryId):sub(1, 5) == 'drop_') and activeSecondaryId or InvServer.NextDropId()
    return {
        id = freshId,
        label = 'A Terra (Trascina qui per gettare)',
        maxSlots = InvConfig.DropMaxSlots or 25,
        maxWeight = InvConfig.DropMaxWeight or 60000,
        weight = 0,
        items = {}
    }
end

function InvServer.BuildInternalStashPayload(src, internalId)
    if type(internalId) ~= 'string' or internalId == '' then return nil end
    local isKeys = internalId:sub(1, 11) == 'stash_keys_'
    local isBag = internalId:sub(1, 10) == 'stash_bag_'
    local isAmmo = internalId:sub(1, 11) == 'stash_ammo_'
    if not isKeys and not isBag and not isAmmo then return nil end
    if not CheckStashAccess(src, internalId) then return nil end
    if isBag and not InvServer.PlayerCarriesBagStash(src, internalId) then return nil end
    if isAmmo and not InvServer.PlayerCarriesAmmoStash(src, internalId) then return nil end

    local st = isKeys and InvServer.GetPlayerKeyringStash(src) or InvServer.GetContainerRef(src, internalId)
    if not st then return nil end
    InvServer.AnnotateUsableFlags(st.items)
    return {
        id = st.id,
        kind = isKeys and 'keys' or (isAmmo and 'ammo' or 'bag'),
        label = st.label,
        maxSlots = st.maxSlots,
        maxWeight = st.maxWeight,
        weight = InvServer.CalculateCurrentWeight(st.items),
        items = st.items
    }
end

function InvServer.BuildInternalStashesMap(src, activeInternalIds, legacySingleId)
    local out = {}
    local seen = {}
    if type(activeInternalIds) == 'table' then
        for _, id in ipairs(activeInternalIds) do
            if type(id) == 'string' and id ~= '' and not seen[id] then
                seen[id] = true
                local payload = InvServer.BuildInternalStashPayload(src, id)
                if payload then
                    out[id] = payload
                end
            end
        end
    end
    if type(legacySingleId) == 'string' and legacySingleId ~= '' and not seen[legacySingleId] then
        local payload = InvServer.BuildInternalStashPayload(src, legacySingleId)
        if payload then
            out[legacySingleId] = payload
        end
    end
    return out
end

lib.callback.register('arcane_inventory:openVehicleStorage', function(src, data)
    local okAccess, accessErr = ValidateContainerAccess(src, 'player', 'open')
    if not okAccess then
        if accessErr then Core:Notify(src, accessErr, 'error') end
        return nil
    end
    if type(data) ~= 'table' or not data.plate then return nil end

    local cleanPlate = tostring(data.plate):gsub('^%s*(.-)%s*$', '%1'):gsub('[^%w]', ''):upper()
    if cleanPlate == '' then
        Core:Notify(src, 'Questo veicolo non ha una targa valida.', 'error')
        return nil
    end
    if data.kind ~= 'glovebox' and data.kind ~= 'trunk' then return nil end

    local storageKind = data.kind == 'trunk' and 'trunk' or 'glovebox'
    local stashId = 'stash_' .. storageKind .. '_' .. cleanPlate
    local allowed, vehicle = CheckStashAccess(src, stashId)
    if not allowed then
        Core:Notify(src, 'Veicolo non accessibile. Controlla distanza, chiavi e posizione.', 'error')
        return nil
    end
    local label, slots, maxWeight

    if storageKind == 'glovebox' then
        local gbCfg = (InvConfig.VehicleStorage and InvConfig.VehicleStorage.Glovebox) or { slots = 8, maxWeight = 10000 }
        label = ('Portaoggetti Auto • Targa %s'):format(cleanPlate)
        slots = gbCfg.slots
        maxWeight = gbCfg.maxWeight
    else
        local cap = GetVehicleTrunkCapacity(data.vehClass, GetEntityModel(vehicle))
        label = ('Bagagliaio Auto • Targa %s'):format(cleanPlate)
        slots = cap.slots
        maxWeight = cap.maxWeight
    end

    if not EnsurePersistentStash(stashId, label, slots, maxWeight) then
        Core:Notify(src, 'Impossibile caricare il deposito del veicolo.', 'error')
        return nil
    end
    local coreObj = Core:GetCoreObject()

    return {
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, stashId),
        skillsDef = coreObj and coreObj.Skills or {}
    }
end)

lib.callback.register('arcane_inventory:prepareWorldStash', function(src, worldStashIndex)
    local okAccess, accessErr = ValidateContainerAccess(src, 'player', 'open')
    if not okAccess then
        return { ok = false, reason = accessErr or 'Non disponibile.' }
    end

    local info = Core:GetPlayerInfo(src)
    if not info then return { ok = false } end

    local cfg = InvConfig.WorldStashes and InvConfig.WorldStashes[tonumber(worldStashIndex) or 0]
    if not cfg then return { ok = false } end

    local maxWorldDist = InvServer.GetLimit('WorldStashDistance', 6.0)
    local ped = GetPlayerPed(src)
    local pCoords = GetEntityCoords(ped)
    if #(pCoords - vec3(cfg.coords.x, cfg.coords.y, cfg.coords.z)) > maxWorldDist then
        return { ok = false, reason = 'Sei troppo lontano dal contenitore.' }
    end

    local snap = Core:GetSurvivorSnapshot(src)
    local fac = snap and snap.faction or nil

    if cfg.faction and (not fac or fac.name ~= cfg.faction) then
        return { ok = false, reason = 'Questo deposito appartiene a un\'altra fazione!' }
    end
    if cfg.minGrade and (not fac or (fac.grade or 0) < cfg.minGrade) then
        return { ok = false, reason = 'Grado fazione insufficiente per accedere a questo deposito.' }
    end

    local stashId, label, owner
    if cfg.personal then
        stashId = ('stash_locker_%s_%s'):format(cfg.id, info.stateId)
        label = ('%s (%s)'):format(cfg.label, info.name)
        owner = info.identifier
    elseif cfg.faction then
        stashId = ('stash_faction_%s_%s'):format(cfg.faction, cfg.id)
        label = cfg.label
    else
        stashId = ('stash_world_%s'):format(cfg.id)
        label = cfg.label
    end

    StashRuntimeMeta[stashId] = {
        coords = { x = cfg.coords.x, y = cfg.coords.y, z = cfg.coords.z },
        maxDistance = maxWorldDist,
        faction = cfg.faction or nil,
        minGrade = cfg.minGrade or nil,
        ownerIdentifier = owner or nil
    }

    EnsurePersistentStash(stashId, label, cfg.slots or 30, cfg.maxWeight or 60000, owner)
    return { ok = true, stashId = stashId }
end)

local function collectBackpacksFromItems(itemsMap, visited, bagEntries)
    if type(itemsMap) ~= 'table' then return end
    for _, it in pairs(itemsMap) do
        local subStashId = type(it) == 'table' and it.metadata and (it.metadata.bagStashId or it.metadata.ammoStashId) or nil
        if type(subStashId) == 'string' and subStashId ~= '' then
            local bagId = subStashId:sub(1, 6) == 'stash_' and subStashId or ('stash_' .. subStashId)
            if not visited[bagId] then
                visited[bagId] = true
                local bst = PeekPersistentStash(bagId)
                if bst and type(bst.items) == 'table' then
                    bagEntries[#bagEntries + 1] = {
                        kind = 'backpack',
                        id = bst.id,
                        label = bst.label or it.label or 'Zaino',
                        items = bst.items,
                        stashObj = bst,
                        maxSlots = bst.maxSlots or InvServer.GetBaseMaxSlots()
                    }
                end
            end
        end
    end
end

local function collectAreaPoolContainers(src, extraSpec)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return {}, {} end
    extraSpec = type(extraSpec) == 'table' and extraSpec or {}

    local visited = { player = true }
    local playerEntries = {
        {
            kind = 'player',
            id = 'player',
            label = 'Inventario Personale',
            items = pState.inventory,
            equipment = pState.equipment,
            maxSlots = InvServer.GetBaseMaxSlots()
        }
    }
    local bagEntries = {}
    local crateEntries = {}
    local vehicleEntries = {}
    local dropEntries = {}
    local crateSummaries = {}
    local vehiclePlates = {}

    if pState.equipment and pState.equipment.back then
        collectBackpacksFromItems({ back = pState.equipment.back }, visited, bagEntries)
    end
    if pState.equipment and pState.equipment.ammo then
        collectBackpacksFromItems({ ammo = pState.equipment.ammo }, visited, bagEntries)
    end
    collectBackpacksFromItems(pState.inventory, visited, bagEntries)

    if type(extraSpec.stashIds) == 'table' then
        for _, rawId in ipairs(extraSpec.stashIds) do
            if type(rawId) == 'string' and rawId ~= '' then
                local cid = rawId:sub(1, 6) == 'stash_' and rawId or ('stash_' .. rawId)
                if not visited[cid] and CheckStashAccess(src, cid) then
                    visited[cid] = true
                    local cst = PeekPersistentStash(cid)
                    if cst and type(cst.items) == 'table' then
                        local itemCount, uniqueCount = 0, 0
                        for _, it in pairs(cst.items) do
                            local c = tonumber(it and it.count) or 0
                            if c > 0 then
                                itemCount = itemCount + c
                                uniqueCount = uniqueCount + 1
                            end
                        end
                        crateSummaries[cid] = {
                            id = cid,
                            label = cst.label or 'Cassa Base',
                            itemCount = itemCount,
                            uniqueItems = uniqueCount,
                            weight = InvServer.CalculateCurrentWeight(cst.items),
                            maxWeight = cst.maxWeight or 50000,
                            maxSlots = cst.maxSlots or 30
                        }
                        crateEntries[#crateEntries + 1] = {
                            kind = 'crate',
                            id = cst.id,
                            label = cst.label or 'Cassa Base',
                            items = cst.items,
                            stashObj = cst,
                            maxSlots = cst.maxSlots or 60
                        }
                        collectBackpacksFromItems(cst.items, visited, bagEntries)
                    else
                        crateSummaries[cid] = {
                            id = cid,
                            label = 'Cassa Base',
                            itemCount = 0,
                            uniqueItems = 0,
                            weight = 0,
                            maxWeight = 50000,
                            maxSlots = 30
                        }
                    end
                end
            end
        end
    end

    local area = type(extraSpec.area) == 'table' and extraSpec.area or nil
    local ax = area and tonumber(area.x)
    local ay = area and tonumber(area.y)
    local ar = area and tonumber(area.radius) or 0

    if ax and ay and ar > 0 then
        local vehMaxSq = (ar + 2.5) * (ar + 2.5)
        local visitedPlates = {}
        local okVehs, allVehs = pcall(GetAllVehicles)
        if okVehs and type(allVehs) == 'table' then
            for _, veh in ipairs(allVehs) do
                if veh and veh > 0 and DoesEntityExist(veh) then
                    local vc = GetEntityCoords(veh)
                    local dx, dy = vc.x - ax, vc.y - ay
                    if (dx * dx + dy * dy) <= vehMaxSq then
                        local rawPlate = GetVehicleNumberPlateText(veh) or ''
                        local cleanPlate = tostring(rawPlate):gsub('^%s*(.-)%s*$', '%1'):gsub('[^%w]', ''):upper()
                        if cleanPlate ~= '' and not visitedPlates[cleanPlate] then
                            visitedPlates[cleanPlate] = true
                            local trunkId = 'stash_trunk_' .. cleanPlate
                            local gloveId = 'stash_glovebox_' .. cleanPlate
                            do
                                local addedForPlate = false
                                for _, vid in ipairs({ trunkId, gloveId }) do
                                    if not visited[vid] and CheckStashAccess(src, vid) then
                                        visited[vid] = true
                                        local vst = PeekPersistentStash(vid)
                                        if vst and type(vst.items) == 'table' then
                                            addedForPlate = true
                                            vehicleEntries[#vehicleEntries + 1] = {
                                                kind = 'vehicle',
                                                id = vst.id,
                                                plate = cleanPlate,
                                                label = vst.label or ('Veicolo [%s]'):format(cleanPlate),
                                                items = vst.items,
                                                stashObj = vst,
                                                maxSlots = vst.maxSlots or 40
                                            }
                                            collectBackpacksFromItems(vst.items, visited, bagEntries)
                                        end
                                    end
                                end
                                if addedForPlate then
                                    vehiclePlates[#vehiclePlates + 1] = cleanPlate
                                end
                            end
                        end
                    end
                end
            end
        end

        local dropMaxSq = (ar + 1.5) * (ar + 1.5)
        for dropId, d in pairs(Drops) do
            if not visited[dropId] and d and d.coords and type(d.items) == 'table' and next(d.items) ~= nil then
                local dx, dy = (tonumber(d.coords.x) or 0) - ax, (tonumber(d.coords.y) or 0) - ay
                if (dx * dx + dy * dy) <= dropMaxSq then
                    visited[dropId] = true
                    dropEntries[#dropEntries + 1] = {
                        kind = 'drop',
                        id = dropId,
                        label = d.label or 'Scorte a Terra',
                        items = d.items,
                        dropObj = d,
                        maxSlots = d.maxSlots or InvConfig.DropMaxSlots or 30
                    }
                    collectBackpacksFromItems(d.items, visited, bagEntries)
                end
            end
        end
    end

    local ordered = {}
    for _, list in ipairs({ playerEntries, bagEntries, crateEntries, vehicleEntries, dropEntries }) do
        for _, entry in ipairs(list) do
            ordered[#ordered + 1] = entry
        end
    end

    return ordered, {
        crateSummaries = crateSummaries,
        sources = {
            backpacks = #bagEntries,
            crates = #crateEntries,
            vehicles = #vehiclePlates,
            vehicleContainers = #vehicleEntries,
            vehiclePlates = vehiclePlates,
            drops = #dropEntries
        }
    }
end

function GetPlayerAndContainersPool(src, extraSpec)
    local ordered, meta = collectAreaPoolContainers(src, extraSpec)
    local totals = {}
    local playerTotals = {}
    local bagTotals = {}
    local crateTotals = {}
    local vehicleTotals = {}
    local dropTotals = {}
    local externalTotals = {}

    for _, entry in ipairs(ordered) do
        for _, it in pairs(entry.items or {}) do
            if type(it) == 'table' and it.name then
                local qty = math.floor(tonumber(it.count) or 0)
                if qty > 0 then
                    local def = GetItemDefinition(it.name)
                    local key = (def and def.name) or it.name
                    totals[key] = (totals[key] or 0) + qty
                    if entry.kind == 'player' then
                        playerTotals[key] = (playerTotals[key] or 0) + qty
                    else
                        externalTotals[key] = (externalTotals[key] or 0) + qty
                        if entry.kind == 'backpack' then
                            bagTotals[key] = (bagTotals[key] or 0) + qty
                        elseif entry.kind == 'crate' then
                            crateTotals[key] = (crateTotals[key] or 0) + qty
                        elseif entry.kind == 'vehicle' then
                            vehicleTotals[key] = (vehicleTotals[key] or 0) + qty
                        elseif entry.kind == 'drop' then
                            dropTotals[key] = (dropTotals[key] or 0) + qty
                        end
                    end
                end
            end
        end

        if entry.kind == 'player' and type(entry.equipment) == 'table' then
            for slotKeyName in pairs(UtilityEquipSlots) do
                local eq = entry.equipment[slotKeyName]
                if type(eq) == 'table' and eq.name then
                    local qty = math.max(1, math.floor(tonumber(eq.count) or 1))
                    local def = GetItemDefinition(eq.name)
                    local key = (def and def.name) or eq.name
                    totals[key] = (totals[key] or 0) + qty
                    playerTotals[key] = (playerTotals[key] or 0) + qty
                end
            end
        end
    end

    return {
        totals = totals,
        playerTotals = playerTotals,
        externalTotals = externalTotals,
        bagTotals = bagTotals,
        crateTotals = crateTotals,
        vehicleTotals = vehicleTotals,
        dropTotals = dropTotals,
        crateSummaries = meta.crateSummaries or {},
        sources = meta.sources or { backpacks = 0, crates = 0, vehicles = 0, vehiclePlates = {}, drops = 0 }
    }
end

function RemoveItemsFromPool(src, costMap, extraSpec)
    if type(costMap) ~= 'table' then return false, {} end
    if next(costMap) == nil then return true, {} end

    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return false, costMap end

    local ordered = collectAreaPoolContainers(src, extraSpec)
    local available = {}
    for _, entry in ipairs(ordered) do
        for _, it in pairs(entry.items or {}) do
            if type(it) == 'table' and it.name then
                local qty = math.floor(tonumber(it.count) or 0)
                if qty > 0 then
                    local def = GetItemDefinition(it.name)
                    local key = (def and def.name) or it.name
                    available[key] = (available[key] or 0) + qty
                end
            end
        end
        if entry.kind == 'player' and type(entry.equipment) == 'table' then
            for slotKeyName in pairs(UtilityEquipSlots) do
                local eq = entry.equipment[slotKeyName]
                if type(eq) == 'table' and eq.name then
                    local qty = math.max(1, math.floor(tonumber(eq.count) or 1))
                    local def = GetItemDefinition(eq.name)
                    local key = (def and def.name) or eq.name
                    available[key] = (available[key] or 0) + qty
                end
            end
        end
    end

    local normalizedCost = {}
    local missing, ok = {}, true
    for rawName, rawCount in pairs(costMap) do
        local need = math.floor(tonumber(rawCount) or 0)
        if need > 0 then
            local def = GetItemDefinition(rawName)
            local key = (def and def.name) or rawName
            normalizedCost[key] = (normalizedCost[key] or 0) + need
        end
    end

    for itemName, need in pairs(normalizedCost) do
        local have = available[itemName] or 0
        if have < need then
            ok = false
            missing[itemName] = need - have
        end
    end
    if not ok then
        return false, missing
    end

    local snapshots = {}
    for idx, entry in ipairs(ordered) do
        snapshots[idx] = {
            entry = entry,
            items = table.clone(entry.items or {}),
            equipment = entry.kind == 'player' and table.clone(entry.equipment or {}) or nil
        }
    end

    local playerChanged = false
    local dirtyStashes = {}
    local dirtyDrops = {}
    local disarmedCheck = {}
    local hotbarLimit = InvServer.GetHotbarSlots()

    local function consumeFromEntry(entry, targetName, rem)
        local itemsMap = entry.items
        local maxSlots = entry.maxSlots or 60
        local changed = false

        if entry.kind == 'player' then
            for s = maxSlots, (hotbarLimit + 1), -1 do
                if rem <= 0 then break end
                local sk = tostring(s)
                local it = itemsMap[sk]
                if it and ((GetItemDefinition(it.name) and GetItemDefinition(it.name).name or it.name) == targetName) and (tonumber(it.count) or 0) > 0 then
                    local cur = math.floor(tonumber(it.count) or 0)
                    local take = math.min(rem, cur)
                    it.count = cur - take
                    rem = rem - take
                    changed = true
                    if it.count <= 0 then
                        if it.weapon then disarmedCheck[targetName] = true end
                        itemsMap[sk] = nil
                    end
                end
            end
            for s = hotbarLimit, 1, -1 do
                if rem <= 0 then break end
                local sk = tostring(s)
                local it = itemsMap[sk]
                if it and ((GetItemDefinition(it.name) and GetItemDefinition(it.name).name or it.name) == targetName) and (tonumber(it.count) or 0) > 0 then
                    local cur = math.floor(tonumber(it.count) or 0)
                    local take = math.min(rem, cur)
                    it.count = cur - take
                    rem = rem - take
                    changed = true
                    if it.count <= 0 then
                        if it.weapon then disarmedCheck[targetName] = true end
                        itemsMap[sk] = nil
                    end
                end
            end
            if rem > 0 and type(entry.equipment) == 'table' then
                for _, eqKey in ipairs(UtilityEquipSlotOrder) do
                    if rem <= 0 then break end
                    local eq = entry.equipment[eqKey]
                    if eq and ((GetItemDefinition(eq.name) and GetItemDefinition(eq.name).name or eq.name) == targetName) then
                        local cur = math.max(1, math.floor(tonumber(eq.count) or 1))
                        local take = math.min(rem, cur)
                        rem = rem - take
                        changed = true
                        if cur - take <= 0 then
                            entry.equipment[eqKey] = nil
                        else
                            eq.count = cur - take
                        end
                    end
                end
            end
        else
            local keys = {}
            for k, it in pairs(itemsMap) do
                if type(it) == 'table' and ((GetItemDefinition(it.name) and GetItemDefinition(it.name).name or it.name) == targetName) and (tonumber(it.count) or 0) > 0 then
                    keys[#keys + 1] = k
                end
            end
            table.sort(keys, function(a, b) return (tonumber(a) or 0) > (tonumber(b) or 0) end)
            for _, sk in ipairs(keys) do
                if rem <= 0 then break end
                local it = itemsMap[sk]
                if it then
                    local cur = math.floor(tonumber(it.count) or 0)
                    local take = math.min(rem, cur)
                    it.count = cur - take
                    rem = rem - take
                    changed = true
                    if it.count <= 0 then
                        itemsMap[sk] = nil
                    end
                end
            end
        end

        return rem, changed
    end

    for itemName, need in pairs(normalizedCost) do
        local rem = need
        for _, entry in ipairs(ordered) do
            if rem <= 0 then break end
            local changed = false
            rem, changed = consumeFromEntry(entry, itemName, rem)
            if changed then
                if entry.kind == 'player' then
                    playerChanged = true
                elseif entry.stashObj then
                    dirtyStashes[entry.stashObj.id] = entry.stashObj
                elseif entry.kind == 'drop' then
                    dirtyDrops[entry.id] = true
                end
            end
        end

        if rem > 0 then
            for _, snap in ipairs(snapshots) do
                local targetItems = snap.entry.items
                for k in pairs(targetItems) do targetItems[k] = nil end
                for k, v in pairs(snap.items) do targetItems[k] = v end
                if snap.equipment and snap.entry.equipment then
                    for k in pairs(snap.entry.equipment) do snap.entry.equipment[k] = nil end
                    for k, v in pairs(snap.equipment) do snap.entry.equipment[k] = v end
                end
            end
            return false, { [itemName] = rem }
        end
    end

    for itemName, need in pairs(normalizedCost) do
        TriggerEvent('arcane:server:inventoryChanged', src, 'remove', itemName, need)
    end

    for weaponName in pairs(disarmedCheck) do
        if GetItemCount(src, weaponName) <= 0 then
            TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', src, weaponName)
        end
    end

    if playerChanged then
        InvServer.SyncToCoreAndClient(src)
    end

    for _, st in pairs(dirtyStashes) do
        InvDB.SaveStash(st)
    end

    if next(dirtyDrops) ~= nil then
        local anyRemainingModified = false
        for dropId in pairs(dirtyDrops) do
            local d = Drops[dropId]
            if d and next(d.items) == nil then
                Drops[dropId] = nil
            end
            anyRemainingModified = true
        end
        if anyRemainingModified then
            TriggerClientEvent('arcane_inventory:client:syncDrops', -1, GetPublicDrops())
        end
    end

    return true, {}
end
