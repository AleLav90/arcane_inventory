local function getCore()
    return InvServer.Core
end

local function notify(src, msg, nType, dur)
    local Core = getCore()
    if Core and Core.Notify then
        Core:Notify(src, msg, nType or 'inform', dur or 3500)
    else
        TriggerClientEvent('ox_lib:notify', src, { title = InvLocale.text('Inventario', src), description = InvLocale.text(msg, src), type = nType or 'inform', duration = dur or 3500 })
    end
end

function InvServer.NotifyPlayer(src, msg, nType, dur)
    notify(src, msg, nType, dur)
end

function InvServer.IsPlayerAliveAndReady(src)
    local Core = getCore()
    local info = Core and Core:GetPlayerInfo(src) or nil
    if not info or info.isDead or info.isDowned then return false end
    local ped = GetPlayerPed(src)
    if not ped or ped <= 0 or not DoesEntityExist(ped) or GetEntityHealth(ped) <= 0 then return false end
    return true
end

function InvServer.GetDistanceToPartner(src, partnerId)
    local pedA = GetPlayerPed(src)
    if not pedA or pedA <= 0 or not DoesEntityExist(pedA) then return 999.0 end
    local cA = GetEntityCoords(pedA)

    if partnerId == -1 then
        local bot = TestTradeBots[src]
        if not bot or not bot.active or not bot.coords then return 999.0 end
        return #(cA - vec3(bot.coords.x, bot.coords.y, bot.coords.z))
    end

    local pedB = GetPlayerPed(partnerId)
    if not pedB or pedB <= 0 or not DoesEntityExist(pedB) then return 999.0 end
    return #(cA - GetEntityCoords(pedB))
end

function InvServer.IsPlayerWearingMask(targetSrc)
    local pState = InvPlayers and InvPlayers[targetSrc]
    if pState and pState.equipment and pState.equipment.face ~= nil then
        return true
    end
    local ped = GetPlayerPed(targetSrc)
    if ped and ped > 0 and DoesEntityExist(ped) then
        local ok, drawable = pcall(GetPedDrawableVariation, ped, 1)
        if ok and tonumber(drawable) and tonumber(drawable) > 0 then
            return true
        end
    end
    return false
end

function InvServer.GetPublicTradeDisplayName(targetSrc, isBot, botOwnerSrc)
    if isBot then
        local bot = botOwnerSrc and TestTradeBots[botOwnerSrc]
        return (bot and bot.name) or '🧪 [BOT TEST] Sconosciuto [#BOT]', false
    end

    local mode = tostring(InvConfig.PlayerPrivacyMode or 'anonymous'):lower()
    local masked = InvServer.IsPlayerWearingMask(targetSrc)

    if mode == 'anonymous' or (mode == 'masked_only' and masked) then
        local anonLabel = masked
            and ('Individuo Mascherato [#%d]'):format(targetSrc)
            or ('Sconosciuto [#%d]'):format(targetSrc)
        return anonLabel, masked
    end

    local Core = getCore()
    local tInfo = Core and Core:GetPlayerInfo(targetSrc) or nil
    local realName = (tInfo and tInfo.name) or GetPlayerName(targetSrc) or ('Sconosciuto [#%d]'):format(targetSrc)
    return realName, masked
end

local function createFreshBotInventory()
    local items = {}
    local samples = {
        { name = 'bandage',       count = 3 },
        { name = 'ammo_9mm',      count = 45 },
        { name = 'mre_ration',    count = 1 },
        { name = 'scrap_metal',   count = 4 },
        { name = 'WEAPON_PISTOL', count = 1 }
    }
    local slot = 1
    for _, entry in ipairs(samples) do
        local def = GetItemDefinition(entry.name)
        if def then
            items[tostring(slot)] = InvServer.MakeSlotItem(def, slot, entry.count, { durability = 100 })
            slot = slot + 1
        end
    end
    return items
end

local function createFreshBotEquipment()
    local eq = {}

    local bagDef = GetItemDefinition('backpack_tactical')
    if bagDef then
        local bagItem = InvServer.MakeSlotItem(bagDef, 'back', 1, { durability = 100 })
        local bagId = bagItem.metadata and bagItem.metadata.bagStashId
        if bagId then
            local st = EnsurePersistentStash(bagId, 'Zaino: Zaino Tattico [#' .. bagId:sub(-6) .. ']', bagDef.bagStash.slots or 14, bagDef.bagStash.maxWeight or 25000)
            if st then
                st.items = {}
                local wDef = GetItemDefinition('water')
                local mDef = GetItemDefinition('medkit')
                local eDef = GetItemDefinition('electronics')
                if wDef then st.items['1'] = InvServer.MakeSlotItem(wDef, 1, 2, { durability = 100 }) end
                if mDef then st.items['2'] = InvServer.MakeSlotItem(mDef, 2, 1, { durability = 100 }) end
                if eDef then st.items['3'] = InvServer.MakeSlotItem(eDef, 3, 3, { durability = 100 }) end
                InvDB.SaveStash(st)
            end
        end
        eq.back = bagItem
    end

    local pouchDef = GetItemDefinition('ammo_pouch_small')
    if pouchDef then
        local pouchItem = InvServer.MakeSlotItem(pouchDef, 'ammo', 1, { durability = 100 })
        local ammoId = pouchItem.metadata and pouchItem.metadata.ammoStashId
        if ammoId then
            local ast = EnsurePersistentStash(ammoId, 'Borsello Portamunizioni [#' .. ammoId:sub(-6) .. ']', pouchDef.ammoStash.slots or 6, pouchDef.ammoStash.maxWeight or 6000)
            if ast then
                ast.items = {}
                local aDef = GetItemDefinition('ammo_9mm')
                if aDef then ast.items['1'] = InvServer.MakeSlotItem(aDef, 1, 60, { durability = 100 }) end
                InvDB.SaveStash(ast)
            end
        end
        eq.ammo = pouchItem
    end

    local helmDef = GetItemDefinition('helmet_ballistic')
    if helmDef then eq.head = InvServer.MakeSlotItem(helmDef, 'head', 1, { durability = 95 }) end

    local vestDef = GetItemDefinition('vest_tactical')
    if vestDef then eq.body = InvServer.MakeSlotItem(vestDef, 'body', 1, { durability = 88 }) end

    return eq
end

function InvServer.BotCanCarry(bot, itemName, count, metadata)
    local def = GetItemDefinition(itemName)
    if not def or not bot then return false end
    local addW = (def.weight or 0) * count
    local curW = InvServer.CalculateCurrentWeight(bot.items)
    if (curW + addW) > (bot.maxWeight or (InvConfig.BaseMaxWeight or 30000)) then return false end

    local capSlots = bot.maxSlots or InvServer.GetBaseMaxSlots()
    local probe = { name = def.name, stack = def.stack ~= false, metadata = metadata }

    if def.stack ~= false then
        for s = 1, capSlots do
            local ex = bot.items[tostring(s)]
            if ex and CanStackItems(ex, probe, def) then return true end
        end
    end

    local needed = (def.stack ~= false) and 1 or count
    local free = 0
    for s = 1, capSlots do
        if not bot.items[tostring(s)] then
            free = free + 1
            if free >= needed then return true end
        end
    end
    return false
end

function InvServer.BotAddItem(bot, itemName, count, metadata)
    local def = GetItemDefinition(itemName)
    if not def or not InvServer.BotCanCarry(bot, itemName, count, metadata) then return false end

    local capSlots = bot.maxSlots or InvServer.GetBaseMaxSlots()
    local probe = { name = def.name, stack = def.stack ~= false, metadata = metadata }

    if def.stack ~= false then
        for s = 1, capSlots do
            local ex = bot.items[tostring(s)]
            if ex and CanStackItems(ex, probe, def) then
                ex.count = (ex.count or 1) + count
                return true
            end
        end
    end

    local rem = count
    for s = 1, capSlots do
        local k = tostring(s)
        if not bot.items[k] then
            local put = (def.stack ~= false) and rem or 1
            bot.items[k] = InvServer.MakeSlotItem(def, s, put, metadata)
            rem = rem - put
            if rem <= 0 then return true end
        end
    end
    return rem <= 0
end

lib.addCommand('tradetest', {
    help = InvLocale.text('Evoca/Configura il Bot di Test (pose: handsup | dead | normal | off) per testare Scambio e Perquisizione Tarkov da solo'),
    params = {
        { name = 'pose', type = 'string', help = InvLocale.text('handsup (default) | dead (a terra) | normal | off'), optional = true }
    },
    restricted = 'group.admin'
}, function(source, args)
    if source <= 0 then return end
    local reqPose = args and args.pose and tostring(args.pose):lower() or nil

    if TestTradeBots[source] and TestTradeBots[source].active then
        if not reqPose or reqPose == 'off' or reqPose == 'stop' then
            if PlayerTradeMap[source] and CancelTradeSession then
                CancelTradeSession(PlayerTradeMap[source], 'Bot di test rimosso.')
            end
            ActiveSearches[source] = nil
            TestTradeBots[source] = nil
            TriggerClientEvent('arcane_inventory:client:despawnTradeTestBot', source)
            notify(source, 'Bot di test rimosso.', 'inform', 3000)
            return
        end

        if reqPose == 'dead' or reqPose == 'handsup' or reqPose == 'normal' then
            TestTradeBots[source].pose = reqPose
            TriggerClientEvent('arcane_inventory:client:setTradeTestBotPose', source, reqPose)
            notify(source, ('Posa del Bot impostata su: %s! Premi [TAB] vicino a lui per provare.'):format(reqPose:upper()), 'success', 4000)
            return
        end
    end

    if reqPose == 'off' or reqPose == 'stop' then return end
    local initialPose = (reqPose == 'dead' or reqPose == 'normal') and reqPose or 'handsup'

    local ped = GetPlayerPed(source)
    if not ped or ped <= 0 or not DoesEntityExist(ped) then return end
    local pCoords = GetEntityCoords(ped)
    local hdg = GetEntityHeading(ped)
    local rad = math.rad(hdg)
    local spawnX = pCoords.x - math.sin(rad) * 1.55
    local spawnY = pCoords.y + math.cos(rad) * 1.55
    local spawnZ = pCoords.z
    local botHeading = (hdg + 180.0) % 360.0

    TestTradeBots[source] = {
        active = true,
        pose = initialPose,
        name = '🧪 [BOT TEST] Sconosciuto [#BOT]',
        coords = { x = spawnX, y = spawnY, z = spawnZ, w = botHeading },
        items = createFreshBotInventory(),
        equipment = createFreshBotEquipment(),
        accounts = {
            cash = 850,
            dirty_money = 420,
            scrap = 65
        },
        maxSlots = InvServer.GetBaseMaxSlots(),
        maxWeight = InvConfig.BaseMaxWeight or 30000
    }

    TriggerClientEvent('arcane_inventory:client:spawnTradeTestBot', source, TestTradeBots[source].coords, TestTradeBots[source].name, initialPose)
    notify(source, ('Bot di test evocato (%s) con Zaino Tattico + Giberna PIENI! Premi [TAB] vicino a lui per Perquisirlo stile Tarkov, oppure usa /tradetest dead | normal | off.'):format(initialPose:upper()), 'success', 6500)
end)

function InvServer.EvaluateTargetSearchability(searcherSrc, targetId, clientReportedState)
    local ds = InvConfig.DeathAndSearch or {}
    if ds.EnableDirectSearch == false then
        return false, 'La perquisizione diretta è disabilitata.'
    end
    if not InvServer.IsPlayerAliveAndReady(searcherSrc) then
        return false, 'Non puoi perquisire in queste condizioni.'
    end

    local maxDist = (tonumber(ds.SearchDistance) or 2.6) + 0.9
    if InvServer.GetDistanceToPartner(searcherSrc, targetId) > maxDist then
        return false, 'Sei troppo lontano dal soggetto!'
    end

    if targetId == -1 then
        local bot = TestTradeBots[searcherSrc]
        if not bot or not bot.active then return false, 'Bot non attivo.' end
        if bot.pose == 'dead' and ds.AllowSearchWhenDownedOrDead ~= false then
            return true, 'downed'
        elseif bot.pose == 'handsup' and ds.AllowSearchWhenHandsUp ~= false then
            if ds.RequireWeaponForHandsUpSearch == true then
                local w = GetSelectedPedWeapon(GetPlayerPed(searcherSrc))
                if not w or w == `WEAPON_UNARMED` then
                    return false, 'Devi impugnare un\'arma per perquisire un soggetto a mani alzate!'
                end
            end
            return true, 'handsup'
        end
        return false, 'Il soggetto non ha le mani alzate, non è ammanettato e non è a terra!'
    end

    local Core = getCore()
    local tInfo = Core and Core:GetPlayerInfo(targetId) or nil
    local tPed = GetPlayerPed(targetId)
    if not tPed or tPed <= 0 or not DoesEntityExist(tPed) then
        return false, 'Soggetto non trovato.'
    end
    local plyState = Player(targetId) and Player(targetId).state

    local isDownOrDead = (tInfo and (tInfo.isDead or tInfo.isDowned))
        or (GetEntityHealth(tPed) <= 0)
        or (plyState and (plyState['arcane:isDead'] == true or plyState.isDead == true or plyState.inlaststand == true))
    if isDownOrDead and ds.AllowSearchWhenDownedOrDead ~= false then
        return true, 'downed'
    end

    local isCuffed = (plyState and (plyState.isCuffed == true or plyState.ishandcuffed == true or plyState.handcuffed == true))
        or (clientReportedState == 'cuffed')
    if isCuffed and ds.AllowSearchWhenCuffed ~= false then
        return true, 'cuffed'
    end

    local isHandsUp = (plyState and plyState.handsup == true)
        or (clientReportedState == 'handsup')
    if isHandsUp and ds.AllowSearchWhenHandsUp ~= false then
        if ds.RequireWeaponForHandsUpSearch == true then
            local w = GetSelectedPedWeapon(GetPlayerPed(searcherSrc))
            if not w or w == `WEAPON_UNARMED` then
                return false, 'Devi impugnare un\'arma per perquisire un soggetto a mani alzate!'
            end
        end
        return true, 'handsup'
    end

    return false, 'Puoi perquisire solo soggetti feriti a terra, ammanettati o con le mani alzate!'
end

local function buildLootableEquipSlotList()
    local list = {}
    local order = TarkovEquipSlotOrder or { 'back', 'ammo', 'head', 'face', 'body', 'hands', 'radio', 'map', 'legs', 'feet' }
    for _, eqSlot in ipairs(order) do
        if InvServer.IsEquipSlotLootable(eqSlot) then
            list[#list + 1] = eqSlot
        end
    end
    return list
end

lib.callback.register('arcane_inventory:beginPlayerSearch', function(src, data)
    if type(data) ~= 'table' then return { ok = false } end
    local targetId = tonumber(data.targetId)
    if not targetId or targetId == src then return { ok = false } end

    if PlayerTradeMap[src] then
        notify(src, 'Completa o annulla prima lo scambio in corso!', 'error', 3000)
        return { ok = false }
    end

    local allowed, reasonOrErr = InvServer.EvaluateTargetSearchability(src, targetId, data.clientState)
    if not allowed then
        notify(src, reasonOrErr, 'error', 3400)
        return { ok = false }
    end

    ActiveSearches[src] = {
        targetId = targetId,
        reason = reasonOrErr,
        clientState = data.clientState
    }

    local ds = InvConfig.DeathAndSearch or {}
    if targetId > 0 and ds.NotifyTargetOnSearch ~= false then
        notify(targetId, '⚠️ Qualcuno ti sta perquisendo!', 'warning', 4000)
    end

    local cid = ('psearch_%s'):format(targetId == -1 and 'bot' or tostring(targetId))
    return {
        ok = true,
        containerId = cid
    }
end)

RegisterNetEvent('arcane_inventory:server:endPlayerSearch', function()
    ActiveSearches[source] = nil
end)

function InvServer.TakeSearchedCurrency(searcherSrc, targetId, accountKey, requestedAmount)
    local cCfg = InvServer.GetCurrencyConfig(accountKey)
    local req = math.floor(tonumber(requestedAmount) or 0)
    if not cCfg or cCfg.searchable == false or req <= 0 then
        return false, 0
    end

    if targetId == -1 then
        local bot = TestTradeBots[searcherSrc]
        if not bot or type(bot.accounts) ~= 'table' then return false, 0 end
        local avail = math.max(0, math.floor(tonumber(bot.accounts[accountKey]) or 0))
        local takeAmt = math.min(req, avail)
        if takeAmt <= 0 then return false, 0 end
        bot.accounts[accountKey] = avail - takeAmt
        if not InvServer.AddAccountBalance(searcherSrc, accountKey, takeAmt, 'Perquisizione Bot') then
            bot.accounts[accountKey] = avail
            return false, 0
        end
        return true, takeAmt
    end

    local avail = InvServer.GetAccountBalance(targetId, accountKey)
    local takeAmt = math.min(req, avail)
    if takeAmt <= 0 then return false, 0 end

    if not InvServer.RemoveAccountBalance(targetId, accountKey, takeAmt, 'Perquisizione subita') then
        return false, 0
    end
    if not InvServer.AddAccountBalance(searcherSrc, accountKey, takeAmt, 'Perquisizione effettuata') then
        InvServer.AddAccountBalance(targetId, accountKey, takeAmt, 'Ripristino perquisizione')
        return false, 0
    end

    InvServer.SyncToCoreAndClient(targetId)
    local ds = InvConfig.DeathAndSearch or {}
    if ds.NotifyTargetOnSearch ~= false then
        notify(targetId, ('⚠️ Ti hanno sottratto %s (%s)!'):format(InvServer.FormatCurrencyValue(accountKey, takeAmt), cCfg.label or accountKey), 'warning', 3800)
    end
    return true, takeAmt
end

InvInternal.BuildLivePlayerSearchContainer = function(src, containerId)
    local sess = ActiveSearches[src]
    if not sess then return nil end

    local rawSuffix = tostring(containerId):sub(9)
    local targetId = (rawSuffix == 'bot') and -1 or tonumber(rawSuffix)
    if not targetId or sess.targetId ~= targetId then return nil end

    local stillValid, curReason = InvServer.EvaluateTargetSearchability(src, targetId, sess.clientState)
    if not stillValid then
        ActiveSearches[src] = nil
        TriggerClientEvent('arcane_inventory:client:forceCloseSearch', src, 'Perquisizione interrotta: il soggetto non è più perquisibile o si è allontanato.')
        return nil
    end

    local baseInvSlots = InvServer.GetBaseMaxSlots()
    local equipOrder = buildLootableEquipSlotList()
    local totalSlots = baseInvSlots + #equipOrder

    local targetInv, targetEq, maxW
    if targetId == -1 then
        local bot = TestTradeBots[src]
        if not bot then return nil end
        targetInv = bot.items or {}
        targetEq = bot.equipment or {}
        maxW = bot.maxWeight or (InvConfig.BaseMaxWeight or 30000)
    else
        local tState = InvServer.EnsurePlayerLoaded(targetId)
        if not tState then return nil end
        targetInv = tState.inventory or {}
        targetEq = tState.equipment or {}
        maxW = InvServer.CalculateMaxWeight(targetId)
    end

    local combined = {}
    for s = 1, baseInvSlots do
        local k = tostring(s)
        local it = targetInv[k]
        if it and not (InvConfig.ProtectedItems and InvConfig.ProtectedItems[it.name]) then
            local copy = table.clone(it)
            if type(copy.metadata) == 'table' then
                copy.metadata = table.clone(copy.metadata)
                copy.metadata.locked = nil
            end
            copy.slot = s
            combined[k] = copy
        end
    end

    for idx, eqSlot in ipairs(equipOrder) do
        local worn = targetEq[eqSlot]
        if worn and not (InvConfig.ProtectedItems and InvConfig.ProtectedItems[worn.name]) then
            local starterName = (InvConfig.DeathAndSearch and InvConfig.DeathAndSearch.RestoreStarterClothesOnDeath ~= false and InvConfig.StarterEquipment)
                and InvConfig.StarterEquipment[eqSlot] or nil
            if not starterName or worn.name ~= starterName then
                local vSlot = baseInvSlots + idx
                local copy = table.clone(worn)
                if type(copy.metadata) == 'table' then
                    copy.metadata = table.clone(copy.metadata)
                    copy.metadata.locked = nil
                end
                copy.slot = vSlot
                combined[tostring(vSlot)] = copy
            end
        end
    end

    local currencySlotCount = 0
    for _, accKey in ipairs(InvServer.GetOrderedCurrencyKeys()) do
        local cCfg = InvServer.GetCurrencyConfig(accKey)
        if cCfg and cCfg.searchable ~= false and cCfg.tokenItem then
            local tokDef = GetItemDefinition(cCfg.tokenItem)
            local bal = 0
            if targetId == -1 then
                local bot = TestTradeBots[src]
                bal = math.max(0, math.floor(tonumber(bot and bot.accounts and bot.accounts[accKey]) or 0))
            else
                bal = InvServer.GetAccountBalance(targetId, accKey)
            end
            if tokDef and bal > 0 then
                currencySlotCount = currencySlotCount + 1
                local cSlot = baseInvSlots + #equipOrder + currencySlotCount
                local tokItem = InvServer.MakeSlotItem(tokDef, cSlot, bal, { durability = 100 })
                tokItem.isVirtualCurrency = true
                combined[tostring(cSlot)] = tokItem
            end
        end
    end
    totalSlots = baseInvSlots + #equipOrder + currencySlotCount

    local publicName = InvServer.GetPublicTradeDisplayName(targetId, targetId == -1, src)
    local prefixTitle = curReason == 'downed'
        and 'Perquisizione Corpo'
        or (curReason == 'cuffed' and 'Perquisizione Ammanettato' or 'Perquisizione Soggetto')

    return {
        id = containerId,
        type = 'psearch',
        targetId = targetId,
        baseInvSlots = baseInvSlots,
        equipOrder = equipOrder,
        label = ('%s • %s'):format(prefixTitle, publicName),
        maxSlots = totalSlots,
        maxWeight = maxW + 40000,
        items = combined
    }
end

InvInternal.CommitPlayerSearchContainer = function(src, psContainer)
    if not psContainer or psContainer.type ~= 'psearch' then return end
    local targetId = psContainer.targetId
    local baseInvSlots = psContainer.baseInvSlots or InvServer.GetBaseMaxSlots()
    local equipOrder = psContainer.equipOrder or buildLootableEquipSlotList()

    local targetInv, targetEq
    if targetId == -1 then
        local bot = TestTradeBots[src]
        if not bot then return end
        targetInv = bot.items
        targetEq = bot.equipment
    else
        local tState = InvServer.EnsurePlayerLoaded(targetId)
        if not tState then return end
        targetInv = tState.inventory
        targetEq = tState.equipment
    end

    local removedWeapons = {}
    for s = 1, baseInvSlots do
        local k = tostring(s)
        local prev = targetInv[k]
        local isProtected = prev and InvConfig.ProtectedItems and InvConfig.ProtectedItems[prev.name]
        if not isProtected then
            local updated = psContainer.items[k]
            if prev and prev.weapon and (not updated or updated.name ~= prev.name) then
                removedWeapons[prev.name] = true
            end
            if updated then
                local clean = table.clone(updated)
                clean.slot = s
                targetInv[k] = clean
            else
                targetInv[k] = nil
            end
        end
    end

    local ds = InvConfig.DeathAndSearch or {}
    for idx, eqSlot in ipairs(equipOrder) do
        local vSlotKey = tostring(baseInvSlots + idx)
        local prevWorn = targetEq[eqSlot]
        local starterName = (ds.RestoreStarterClothesOnDeath ~= false and InvConfig.StarterEquipment)
            and InvConfig.StarterEquipment[eqSlot] or nil
        local isStarterKept = prevWorn and starterName and prevWorn.name == starterName

        if not isStarterKept then
            local updatedWorn = psContainer.items[vSlotKey]
            if updatedWorn then
                local cleanWorn = table.clone(updatedWorn)
                cleanWorn.slot = eqSlot
                targetEq[eqSlot] = cleanWorn
            else
                if starterName then
                    local sDef = GetItemDefinition(starterName)
                    targetEq[eqSlot] = sDef and InvServer.MakeSlotItem(sDef, eqSlot, 1, { durability = 100 }) or nil
                else
                    targetEq[eqSlot] = nil
                end
            end
        end
    end

    local Core = getCore()
    local searcherInfo = Core and Core:GetPlayerInfo(src) or nil
    if searcherInfo and searcherInfo.identifier then
        local sState = InvServer.EnsurePlayerLoaded(src)
        for _, it in pairs((sState and sState.inventory) or {}) do
            if it and it.metadata then
                if it.metadata.bagStashId then
                    local bst = PeekPersistentStash(it.metadata.bagStashId)
                    if bst and bst.owner ~= searcherInfo.identifier then
                        bst.owner = searcherInfo.identifier
                        InvDB.SaveStash(bst)
                    end
                end
                if it.metadata.ammoStashId then
                    local ast = PeekPersistentStash(it.metadata.ammoStashId)
                    if ast and ast.owner ~= searcherInfo.identifier then
                        ast.owner = searcherInfo.identifier
                        InvDB.SaveStash(ast)
                    end
                end
            end
        end
    end

    if targetId > 0 then
        for wName in pairs(removedWeapons) do
            if GetItemCount(targetId, wName) <= 0 then
                TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', targetId, wName)
            end
        end
        InvServer.SyncToCoreAndClient(targetId)
    end
end
