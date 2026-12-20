InvServer = InvServer or {}
InvServer.Core = InvBridge or exports['arcane_core']

InvPlayers = InvPlayers or {}
UsableItems = UsableItems or {}
Drops = Drops or {}
LootContainers = LootContainers or {}
Stashes = Stashes or {}
StashGuards = StashGuards or {}
StashRuntimeMeta = StashRuntimeMeta or {}

ActiveTrades = ActiveTrades or {}
PlayerTradeMap = PlayerTradeMap or {}
PendingInvites = PendingInvites or {}
ActiveSearches = ActiveSearches or {}
TestTradeBots = TestTradeBots or {}

EquipmentSlots = {
    head = true,
    face = true,
    body = true,
    back = true,
    hands = true,
    legs = true,
    feet = true,
    map = true,
    radio = true,
    keys = true,
    ammo = true
}

UtilityEquipSlots = {
    map = true,
    radio = true
}

UtilityEquipSlotOrder = { 'radio', 'map' }
TarkovEquipSlotOrder = { 'back', 'ammo', 'head', 'face', 'body', 'hands', 'radio', 'map', 'legs', 'feet' }
WardrobeSlotSet = { head = true, face = true, body = true, back = true, hands = true, legs = true, feet = true }
AmmoTypesList = { 'ammo_9mm', 'ammo_12g', 'ammo_556' }

local Core = InvServer.Core

function InvServer.GetBaseMaxSlots()
    return math.max(5, math.floor(tonumber(InvConfig and InvConfig.BaseMaxSlots) or 35))
end

function InvServer.GetHotbarSlots()
    return math.max(1, math.min(InvServer.GetBaseMaxSlots(), math.floor(tonumber(InvConfig and InvConfig.HotbarSlots) or 5)))
end

function InvServer.GetLimit(key, fallback)
    local lim = InvConfig and InvConfig.Limits
    if type(lim) == 'table' and lim[key] ~= nil then
        return tonumber(lim[key]) or lim[key]
    end
    return fallback
end

function InvServer.SlotKey(slot)
    if type(slot) == 'string' and EquipmentSlots[slot] then
        return slot
    end
    return tostring(math.floor(tonumber(slot) or 0))
end

function InvServer.MakeSlotItem(def, slotIdentifier, count, metadata)
    local meta = type(metadata) == 'table' and table.clone(metadata) or {}
    if meta.durability == nil then meta.durability = 100 end
    if def.weapon and not meta.serial then
        meta.serial = ('ARC-%X'):format(math.random(100000, 999999))
    end
    if def.bagStash and not meta.bagStashId then
        meta.bagStashId = ('stash_bag_%06X%04X'):format(os.time() % 0xFFFFFF, math.random(0x1000, 0xFFFF))
    end
    if def.ammoStash and not meta.ammoStashId then
        meta.ammoStashId = ('stash_ammo_%06X%04X'):format(os.time() % 0xFFFFFF, math.random(0x1000, 0xFFFF))
    end
    local safeCount = math.max(1, math.floor(tonumber(count) or 1))
    return {
        slot = slotIdentifier,
        name = def.name,
        label = meta.label or def.label,
        count = safeCount,
        weight = def.weight or 0,
        stack = def.stack ~= false,
        category = def.category or 'misc',
        equipSlot = def.equipSlot or nil,
        armorBonus = def.armorBonus or nil,
        degrade = def.degrade or nil,
        hasBagStash = def.bagStash ~= nil,
        hasAmmoStash = def.ammoStash ~= nil,
        isCurrencyToken = def.isCurrencyToken == true or nil,
        currencyAccount = def.currencyAccount or nil,
        customBadge = (def.isCurrencyToken and def.currencyAccount and InvServer.FormatCurrencyValue)
            and InvServer.FormatCurrencyValue(def.currencyAccount, safeCount)
            or nil,
        icon = def.icon or '📦',
        image = def.image or nil,
        weapon = def.weapon == true,
        description = meta.description or def.description or '',
        metadata = meta
    }
end

function InvServer.SanitizeItems(rawInv, maxSlotCap)
    local clean = {}
    if type(rawInv) ~= 'table' then return clean end
    local cap = tonumber(maxSlotCap) or InvServer.GetLimit('MaxSanitizeSlots', 120)

    for k, item in pairs(rawInv) do
        local sNum = math.floor(tonumber(k) or tonumber(item and item.slot) or 0)
        if sNum >= 1 and sNum <= cap and type(item) == 'table' and item.name then
            local def = GetItemDefinition(item.name)
            local count = math.floor(tonumber(item.count) or 0)
            if def and count > 0 then
                clean[tostring(sNum)] = InvServer.MakeSlotItem(def, sNum, count, item.metadata)
            end
        end
    end
    return clean
end

function InvServer.SanitizeEquipment(rawEquip)
    local clean = {}
    if type(rawEquip) ~= 'table' then return clean end

    for slotName, item in pairs(rawEquip) do
        if EquipmentSlots[slotName] and type(item) == 'table' and item.name then
            local def = GetItemDefinition(item.name)
            if def and def.equipSlot == slotName then
                clean[slotName] = InvServer.MakeSlotItem(def, slotName, 1, item.metadata)
            end
        end
    end
    return clean
end

function InvServer.CalculateCurrentWeight(inv)
    local total = 0
    for _, item in pairs(inv or {}) do
        if type(item) == 'table' and item.name then
            local def = GetItemDefinition(item.name)
            local unitWeight = (def and def.weight) or item.weight or 0
            total = total + (unitWeight * (tonumber(item.count) or 1))
        end
    end
    return total
end

function InvServer.CalculateMaxWeight(src, overrideEquipment)
    local base = InvConfig.BaseMaxWeight or 30000
    local strengthLvl = 0
    pcall(function()
        strengthLvl = Core:GetSkillLevel(src, 'strength') or 0
    end)
    local skillBonus = strengthLvl * (InvConfig.StrengthBonusPerLevel or 3000)

    local wornBonus = 0
    local pState = InvPlayers[src]
    local equipTable = overrideEquipment or (pState and pState.equipment) or {}
    for _, eqItem in pairs(equipTable) do
        if type(eqItem) == 'table' and eqItem.name then
            local def = GetItemDefinition(eqItem.name)
            if def and def.bonusWeight then
                wornBonus = wornBonus + def.bonusWeight
            end
        end
    end

    return base + skillBonus + wornBonus
end

function InvServer.IsEquipSlotLootable(eqSlot)
    if eqSlot == 'keys' then return false end
    local ds = InvConfig.DeathAndSearch
    if ds and type(ds.LootableEquipmentSlots) == 'table' then
        return ds.LootableEquipmentSlots[eqSlot] == true
    end
    return eqSlot ~= 'legs' and eqSlot ~= 'feet'
end

local UniqueIdentityMetaKeys = {
    'serial',
    'bagStashId',
    'ammoStashId',
    'plate',
    'uid'
}

local IgnoredCompareMetaKeys = {
    durability = true,
    attachments = true,
    locked = true
}

function InvServer.IsItemLocked(item)
    return type(item) == 'table' and type(item.metadata) == 'table' and item.metadata.locked == true
end

local function deepValuesEqual(a, b, depth)
    if a == b then return true end
    if type(a) ~= type(b) then return false end
    if type(a) ~= 'table' then return false end
    depth = (depth or 0) + 1
    if depth > 6 then return false end

    for k, v in pairs(a) do
        if not deepValuesEqual(v, b[k], depth) then
            return false
        end
    end
    for k in pairs(b) do
        if a[k] == nil then
            return false
        end
    end
    return true
end

function CanStackItems(itemA, itemB)
    if type(itemA) ~= 'table' or type(itemB) ~= 'table' then return false end
    if type(itemA.name) ~= 'string' or type(itemB.name) ~= 'string' then return false end
    if itemA.name == '' or itemB.name == '' then return false end

    local defA = GetItemDefinition(itemA.name)
    local defB = GetItemDefinition(itemB.name)
    if not defA or not defB then return false end
    if defA.name ~= defB.name then return false end
    if defA.stack == false or itemA.stack == false or itemB.stack == false then return false end
    if defA.weapon or defA.bagStash or defA.ammoStash or defA.equipSlot then return false end
    if (itemA.label or defA.label) ~= (itemB.label or defB.label) then return false end

    local metaA = type(itemA.metadata) == 'table' and itemA.metadata or {}
    local metaB = type(itemB.metadata) == 'table' and itemB.metadata or {}

    for i = 1, #UniqueIdentityMetaKeys do
        local uk = UniqueIdentityMetaKeys[i]
        if (metaA[uk] ~= nil and metaA[uk] ~= '') or (metaB[uk] ~= nil and metaB[uk] ~= '') then
            return false
        end
    end

    if (type(metaA.attachments) == 'table' and next(metaA.attachments) ~= nil)
        or (type(metaB.attachments) == 'table' and next(metaB.attachments) ~= nil)
    then
        return false
    end

    local durA = math.floor((tonumber(metaA.durability) or 100) + 0.5)
    local durB = math.floor((tonumber(metaB.durability) or 100) + 0.5)
    if durA ~= durB then
        return false
    end

    for k, v in pairs(metaA) do
        if not IgnoredCompareMetaKeys[k] then
            if not deepValuesEqual(v, metaB[k], 0) then
                return false
            end
        end
    end
    for k, v in pairs(metaB) do
        if not IgnoredCompareMetaKeys[k] and metaA[k] == nil and v ~= nil then
            return false
        end
    end

    return true
end

InvServer.CanStackItems = CanStackItems

function InvServer.WrapStashGuardCallback(fn)
    local t = type(fn)
    if t == 'function' then
        return fn
    end
    if t == 'table' then
        local mt = getmetatable(fn)
        if (mt and mt.__call ~= nil) or fn.__cfx_functionReference ~= nil then
            return function(...)
                return fn(...)
            end
        end
    end
    return nil
end

function InvServer.IsPlayerAliveForInventory(src)
    local info = Core:GetPlayerInfo(src)
    if info and (info.isDead or info.isDowned) then
        return false
    end
    local ply = Player(src)
    if ply and ply.state and (ply.state['arcane:isDead'] == true or ply.state.isDead == true) then
        return false
    end
    local ped = GetPlayerPed(src)
    if ped and ped > 0 and DoesEntityExist(ped) and GetEntityHealth(ped) <= 0 then
        return false
    end
    return true
end

function InvServer.FindSpawnedVehicleByPlate(cleanPlate, src)
    if not cleanPlate or cleanPlate == '' then return nil end
    local ok, allVehs = pcall(GetAllVehicles)
    if not ok or type(allVehs) ~= 'table' then return nil end
    for i = 1, #allVehs do
        local veh = allVehs[i]
        if veh and veh > 0 and DoesEntityExist(veh) then
            local raw = GetVehicleNumberPlateText(veh) or ''
            local norm = tostring(raw):gsub('^%s*(.-)%s*$', '%1'):gsub('[^%w]', ''):upper()
            if norm == cleanPlate and (not src or GetEntityRoutingBucket(veh) == GetPlayerRoutingBucket(src)) then
                return veh
            end
        end
    end
    return nil
end

function CheckStashAccess(src, stashId)
    if type(stashId) ~= 'string' then return false end
    if stashId:sub(1, 6) ~= 'stash_' then
        stashId = 'stash_' .. stashId
    end

    if stashId:sub(1, 9):lower() == 'stash_ct_' then
        if stashId:sub(1, 9) ~= 'stash_ct_' or not StashGuards.stash_ct_ then
            return false
        end
    end

    if stashId:sub(1, 11) == 'stash_keys_' then
        local expectedId = InvServer.GetPlayerKeyringStashId and InvServer.GetPlayerKeyringStashId(src) or nil
        return expectedId ~= nil and stashId == expectedId
    end

    if stashId:sub(1, 10) == 'stash_bag_' then
        if InvServer.PlayerCarriesBagStash and not InvServer.PlayerCarriesBagStash(src, stashId) then
            return false
        end
    elseif stashId:sub(1, 11) == 'stash_ammo_' then
        if InvServer.PlayerCarriesAmmoStash and not InvServer.PlayerCarriesAmmoStash(src, stashId) then
            return false
        end
    end

    for prefix, guardCb in pairs(StashGuards) do
        if stashId:sub(1, #prefix) == prefix then
            local ok, allowed = pcall(guardCb, src, stashId)
            if not ok or not allowed then
                return false
            end
        end
    end

    local rtMeta = StashRuntimeMeta[stashId]
    if rtMeta then
        if rtMeta.ownerIdentifier then
            local info = Core:GetPlayerInfo(src)
            if not info or info.identifier ~= rtMeta.ownerIdentifier then
                return false
            end
        end
        if rtMeta.faction or rtMeta.minGrade then
            local snap = Core:GetSurvivorSnapshot(src)
            local fac = snap and snap.faction or nil
            if rtMeta.faction and (not fac or fac.name ~= rtMeta.faction) then
                return false
            end
            if rtMeta.minGrade and (not fac or (tonumber(fac.grade) or 0) < rtMeta.minGrade) then
                return false
            end
        end
        if rtMeta.coords then
            local ped = GetPlayerPed(src)
            if not ped or ped <= 0 or not DoesEntityExist(ped) then return false end
            local maxDist = rtMeta.maxDistance or InvServer.GetLimit('WorldStashDistance', 6.0)
            if #(GetEntityCoords(ped) - vec3(rtMeta.coords.x, rtMeta.coords.y, rtMeta.coords.z)) > maxDist then
                return false
            end
        end
    end

    local trunkPlate = stashId:match('^stash_trunk_(.*)$')
    local glovePlate = stashId:match('^stash_glovebox_(.*)$')
    if trunkPlate or glovePlate then
        local ped = GetPlayerPed(src)
        if not ped or ped <= 0 or not DoesEntityExist(ped) then return false end
        local veh
        if glovePlate then
            if not InvConfig.VehicleStorage.EnableGloveboxInVehicle or glovePlate == '' then return false end
            veh = GetVehiclePedIsIn(ped, false)
            if not veh or veh == 0 or not DoesEntityExist(veh) then return false end
            if (GetVehicleNumberPlateText(veh) or ''):gsub('[^%w]', ''):upper() ~= glovePlate then return false end
        else
            veh = InvServer.FindSpawnedVehicleByPlate(trunkPlate, src)
            if not veh or not DoesEntityExist(veh) then return false end
            local limit = InvServer.GetLimit('VehicleStashDistance', 6.5)
            if #(GetEntityCoords(ped) - GetEntityCoords(veh)) > limit then return false end
        end
        if GetEntityRoutingBucket(veh) ~= GetPlayerRoutingBucket(src) then return false end
        -- Registered guards above own key, admin and lockpick exceptions.
        if trunkPlate and not StashGuards.stash_trunk_ and InvConfig.Standalone.RequireKeyForLockedTrunk ~= false then
            local lock = GetVehicleDoorLockStatus(veh)
            if not lock or (lock >= 2 and not PlayerHasVehicleKey(src, trunkPlate)) then return false end
        end
        return true, veh
    end

    return true
end

function ValidateContainerAccess(src, containerId, mode)
    src = tonumber(src)
    if not src or src <= 0 then return false, 'invalid_source' end
    if not InvServer.EnsurePlayerLoaded(src) then return false, 'not_loaded' end

    mode = mode or 'read'
    if mode ~= 'system' then
        if not InvServer.IsPlayerAliveForInventory(src) then
            return false, 'Non puoi operare sull\'inventario in queste condizioni!'
        end
        if PlayerTradeMap[src] and mode ~= 'open' then
            return false, 'Completa o annulla prima lo scambio in corso!'
        end
    end

    if not containerId or containerId == '' or containerId == 'player' or containerId == 'equipment' or containerId == '__personal__' then
        return true, nil
    end

    containerId = tostring(containerId)

    if containerId:sub(1, 8) == 'psearch_' then
        local sess = ActiveSearches[src]
        if not sess then
            return false, 'Sessione di perquisizione terminata.'
        end
        local rawSuffix = containerId:sub(9)
        local targetId = (rawSuffix == 'bot') and -1 or tonumber(rawSuffix)
        if not targetId or sess.targetId ~= targetId then
            return false, 'Bersaglio perquisizione non valido.'
        end
        if InvServer.EvaluateTargetSearchability then
            local okSearch, reasonOrErr = InvServer.EvaluateTargetSearchability(src, targetId, sess.clientState)
            if not okSearch then
                return false, reasonOrErr or 'Il soggetto non è più perquisibile.'
            end
        end
        return true, nil
    end

    if containerId:sub(1, 5) == 'drop_' then
        local d = Drops[containerId]
        if d then
            if d.coords then
                local ped = GetPlayerPed(src)
                if not ped or ped <= 0 or not DoesEntityExist(ped) then
                    return false, 'Posizione giocatore non valida.'
                end
                local maxDropDist = (tonumber(InvConfig.DropInteractDistance) or 2.5) + 1.85
                if #(GetEntityCoords(ped) - vec3(d.coords.x, d.coords.y, d.coords.z)) > maxDropDist then
                    return false, 'Sei troppo lontano da questo bottino a terra!'
                end
            end
            return true, nil
        end
        if mode == 'write' or mode == 'open' then
            return true, nil
        end
        return false, 'Questo bottino a terra non è più disponibile.'
    end

    if containerId:sub(1, 5) == 'loot_' then
        local lc = LootContainers[containerId]
        if not lc or (lc.expiresAt and os.time() >= lc.expiresAt) then
            if lc then LootContainers[containerId] = nil end
            return false, 'Questo contenitore ispezionato non è più disponibile.'
        end
        if lc.coords then
            local ped = GetPlayerPed(src)
            if ped and ped > 0 and DoesEntityExist(ped) then
                if #(GetEntityCoords(ped) - vec3(lc.coords.x, lc.coords.y, lc.coords.z)) > 6.0 then
                    return false, 'Sei troppo lontano dal contenitore!'
                end
            end
        end
        return true, nil
    end

    local normStashId = containerId:sub(1, 6) == 'stash_' and containerId or ('stash_' .. containerId)
    if not CheckStashAccess(src, normStashId) then
        return false, 'Non hai il permesso o sei troppo lontano per accedere a questo contenitore!'
    end

    local existing = (Stashes[normStashId] ~= nil) or (PeekPersistentStash and PeekPersistentStash(normStashId) ~= nil)
    if not existing then
        return false, 'Contenitore non trovato.'
    end

    return true, nil
end

InvServer.CheckStashAccess = CheckStashAccess
InvServer.ValidateContainerAccess = ValidateContainerAccess

local ForbiddenCurrencyAccounts = {
    bank = true
}

function InvServer.GetOrderedCurrencyKeys()
    local cfg = InvConfig and InvConfig.Currencies
    if not cfg or cfg.Enabled == false then return {} end
    local order = type(cfg.Order) == 'table' and cfg.Order or { 'cash', 'dirty_money', 'scrap' }
    local out = {}
    for i = 1, #order do
        local k = tostring(order[i] or '')
        if k ~= '' and not ForbiddenCurrencyAccounts[k] then
            local accCfg = cfg.Accounts and cfg.Accounts[k]
            if type(accCfg) == 'table' and accCfg.enabled ~= false then
                out[#out + 1] = k
            end
        end
    end
    return out
end

function InvServer.GetCurrencyConfig(accountKey)
    if type(accountKey) ~= 'string' or accountKey == '' or ForbiddenCurrencyAccounts[accountKey] then
        return nil
    end
    local cfg = InvConfig and InvConfig.Currencies
    if not cfg or cfg.Enabled == false or type(cfg.Accounts) ~= 'table' then
        return nil
    end
    local entry = cfg.Accounts[accountKey]
    if type(entry) ~= 'table' or entry.enabled == false then
        return nil
    end
    return entry
end

function InvServer.GetCurrencyAccountForItemName(itemName)
    if type(itemName) ~= 'string' or itemName == '' then return nil, nil end
    local def = GetItemDefinition(itemName)
    if def and def.isCurrencyToken and type(def.currencyAccount) == 'string' and not ForbiddenCurrencyAccounts[def.currencyAccount] then
        local cCfg = InvServer.GetCurrencyConfig(def.currencyAccount)
        if cCfg then
            return def.currencyAccount, cCfg
        end
    end
    local cfg = InvConfig and InvConfig.Currencies
    if cfg and cfg.Enabled ~= false and type(cfg.Accounts) == 'table' then
        for accKey, entry in pairs(cfg.Accounts) do
            if not ForbiddenCurrencyAccounts[accKey] and type(entry) == 'table' and entry.enabled ~= false and entry.tokenItem == itemName then
                return accKey, entry
            end
        end
    end
    return nil, nil
end

function InvServer.FormatCurrencyValue(accountKey, amount)
    local cCfg = InvServer.GetCurrencyConfig(accountKey)
    local n = math.max(0, math.floor(tonumber(amount) or 0))
    if not cCfg then return tostring(n) end
    return ('%s%d%s'):format(tostring(cCfg.prefix or ''), n, tostring(cCfg.suffix or ''))
end

function InvServer.GetAccountBalance(src, accountKey)
    local cCfg = InvServer.GetCurrencyConfig(accountKey)
    if not cCfg then return 0 end
    local Core = InvServer.Core
    if Core and Core.GetMoney then
        local ok, val = pcall(function() return Core:GetMoney(src, accountKey) end)
        if ok and tonumber(val) then
            return math.max(0, math.floor(tonumber(val)))
        end
    end
    local snap = Core and Core.GetSurvivorSnapshot and Core:GetSurvivorSnapshot(src) or nil
    local bal = snap and snap.accounts and snap.accounts[accountKey]
    return math.max(0, math.floor(tonumber(bal) or 0))
end

function InvServer.AddAccountBalance(src, accountKey, amount, reason)
    local cCfg = InvServer.GetCurrencyConfig(accountKey)
    local delta = math.floor(tonumber(amount) or 0)
    if not cCfg or delta <= 0 then return false end
    local Core = InvServer.Core
    if not Core or not Core.AddMoney then return false end
    local ok, res = pcall(function()
        return Core:AddMoney(src, accountKey, delta, reason or 'Inventario')
    end)
    return ok and res == true
end

function InvServer.RemoveAccountBalance(src, accountKey, amount, reason)
    local cCfg = InvServer.GetCurrencyConfig(accountKey)
    local delta = math.floor(tonumber(amount) or 0)
    if not cCfg or delta <= 0 then return false end
    if InvServer.GetAccountBalance(src, accountKey) < delta then
        return false
    end
    local Core = InvServer.Core
    if not Core or not Core.RemoveMoney then return false end
    local ok, res = pcall(function()
        return Core:RemoveMoney(src, accountKey, delta, reason or 'Inventario')
    end)
    return ok and res == true
end

function InvServer.BuildClientCurrenciesMeta(snap)
    local out = {
        enabled = (InvConfig and InvConfig.Currencies and InvConfig.Currencies.Enabled ~= false) or false,
        order = {},
        defs = {}
    }
    if not out.enabled then return out end
    local uiFeat = snap and snap.uiFeatures
    for _, accKey in ipairs(InvServer.GetOrderedCurrencyKeys()) do
        if not (accKey == 'scrap' and uiFeat and uiFeat.showScrap == false) then
            local cCfg = InvServer.GetCurrencyConfig(accKey)
            if cCfg then
                out.order[#out.order + 1] = accKey
                out.defs[accKey] = {
                    key = accKey,
                    label = cCfg.label or accKey,
                    icon = cCfg.icon or '💵',
                    prefix = cCfg.prefix or '',
                    suffix = cCfg.suffix or '',
                    tokenItem = cCfg.tokenItem,
                    showBadge = cCfg.showBadge,
                    allowGive = cCfg.allowGive ~= false,
                    allowDrop = cCfg.allowDrop ~= false,
                    allowStash = cCfg.allowStash ~= false,
                    allowTrade = cCfg.allowTrade ~= false
                }
            end
        end
    end
    return out
end
