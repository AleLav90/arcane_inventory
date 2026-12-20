local tradeSeq = 100

local function getCore()
    return InvServer.Core
end

local function notify(src, msg, nType, dur)
    InvServer.NotifyPlayer(src, msg, nType, dur)
end

local function getTradeMaxSlots()
    return InvServer.GetLimit('TradeMaxSlots', 12)
end

local function getTradeMaxDistance()
    return tonumber(InvServer.GetLimit('TradeMaxDistance', 3.8)) or 3.8
end

lib.callback.register('arcane_inventory:getNearbyPlayersInfo', function(src, candidateServerIds)
    local Core = getCore()
    local list = {}
    local pedA = GetPlayerPed(src)
    if not pedA or pedA <= 0 or not DoesEntityExist(pedA) then return list end
    local cA = GetEntityCoords(pedA)
    local maxDist = getTradeMaxDistance()

    local bot = TestTradeBots[src]
    if bot and bot.active and bot.coords then
        local dBot = #(cA - vec3(bot.coords.x, bot.coords.y, bot.coords.z))
        if dBot <= maxDist then
            list[#list + 1] = {
                id = -1,
                name = bot.name,
                dist = tonumber(('%.1f'):format(dBot)),
                isTestBot = true
            }
        end
    end

    local seen = {}
    local checkIds = type(candidateServerIds) == 'table' and candidateServerIds or GetPlayers()
    for _, rawId in ipairs(checkIds) do
        local tSrc = tonumber(rawId)
        if tSrc and tSrc > 0 and tSrc ~= src and not seen[tSrc] then
            seen[tSrc] = true
            local pedB = GetPlayerPed(tSrc)
            if pedB and pedB > 0 and DoesEntityExist(pedB) then
                local dist = #(cA - GetEntityCoords(pedB))
                if dist <= maxDist then
                    local tInfo = Core and Core:GetPlayerInfo(tSrc) or nil
                    if tInfo and not tInfo.isDead then
                        local publicName, isMasked = InvServer.GetPublicTradeDisplayName(tSrc, false, nil)
                        list[#list + 1] = {
                            id = tSrc,
                            name = publicName,
                            isMasked = isMasked,
                            dist = tonumber(('%.1f'):format(dist)),
                            isTestBot = false
                        }
                    end
                end
            end
        end
    end

    table.sort(list, function(a, b) return (a.dist or 99) < (b.dist or 99) end)
    return list
end)

lib.callback.register('arcane_inventory:giveItemToPlayer', function(src, data)
    if type(data) ~= 'table' then return { ok = false } end
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or not InvServer.IsPlayerAliveAndReady(src) then return { ok = false } end

    if PlayerTradeMap[src] then
        notify(src, 'Completa o annulla prima lo scambio in corso!', 'error')
        return { ok = false }
    end

    local targetId = tonumber(data.targetId)
    if not targetId or targetId == src then return { ok = false } end

    local isBot = (targetId == -1)
    if isBot then
        if not (TestTradeBots[src] and TestTradeBots[src].active) then
            notify(src, 'Il Bot di test non è più attivo.', 'error')
            return { ok = false }
        end
    else
        if not InvServer.IsPlayerAliveAndReady(targetId) then
            notify(src, 'Il giocatore destinatario non è disponibile o è ferito.', 'error')
            return { ok = false }
        end
    end

    if InvServer.GetDistanceToPartner(src, targetId) > getTradeMaxDistance() then
        notify(src, 'Sei troppo lontano dal giocatore selezionato!', 'error')
        return { ok = false }
    end

    local fromContainer = tostring(data.fromContainer or 'player')
    local okAccess, accessErr = ValidateContainerAccess(src, fromContainer, 'write')
    if not okAccess then
        notify(src, accessErr or 'Non hai accesso a questo contenitore!', 'error')
        return { ok = false }
    end

    local fromInv = InvServer.GetContainerRef(src, fromContainer, { allowCreateDrop = false })
    if not fromInv then return { ok = false } end

    if fromInv.type == 'drop' or fromInv.type == 'loot' or fromInv.type == 'psearch' then
        notify(src, 'Raccogli prima l\'oggetto nello zaino per darlo a qualcuno.', 'error')
        return { ok = false }
    end

    local fromKey = fromInv.type == 'equipment'
        and tostring(data.fromSlot)
        or tostring(math.floor(tonumber(data.fromSlot) or 0))
    local srcItem = fromInv.items[fromKey]
    if not srcItem then return { ok = false } end

    if InvServer.IsItemLocked(srcItem) then
        notify(src, '🔒 Oggetto bloccato nei preferiti! Sbloccalo (ALT+Click o Tasto Destro) prima di cederlo.', 'warning')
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
            notify(src, 'Stai trasportando troppo peso per togliere e cedere questo equipaggiamento!', 'error')
            return { ok = false }
        end
    end

    local giveCount = fromInv.type == 'equipment'
        and 1
        or math.min(srcItem.count or 1, math.max(1, math.floor(tonumber(data.count) or srcItem.count or 1)))

    local metaCopy = table.clone(srcItem.metadata or {})

    if isBot then
        if not InvServer.BotCanCarry(TestTradeBots[src], srcDef.name, giveCount, metaCopy) then
            notify(src, 'Lo zaino del Bot di test è pieno o troppo pesante!', 'error')
            return { ok = false }
        end
    else
        if not CanCarryItem(targetId, srcDef.name, giveCount, metaCopy) then
            notify(src, 'Il giocatore destinatario ha lo zaino pieno o troppo peso!', 'error')
            notify(targetId, 'Qualcuno ha provato a darti un oggetto, ma hai lo zaino pieno!', 'warning')
            return { ok = false }
        end
    end

    if not isBot then
        local Core = getCore()
        local tInfo = Core and Core:GetPlayerInfo(targetId) or nil
        local newOwner = tInfo and tInfo.identifier or nil
        if newOwner then
            if metaCopy.bagStashId then
                local bst = PeekPersistentStash(metaCopy.bagStashId)
                if bst then bst.owner = newOwner InvDB.SaveStash(bst) end
            end
            if metaCopy.ammoStashId then
                local ast = PeekPersistentStash(metaCopy.ammoStashId)
                if ast then ast.owner = newOwner InvDB.SaveStash(ast) end
            end
        end
    end

    if giveCount >= (srcItem.count or 1) then
        fromInv.items[fromKey] = nil
    else
        srcItem.count = (srcItem.count or 1) - giveCount
    end
    if fromInv.type == 'stash' then
        InvDB.SaveStash(fromInv)
    end

    local addedOk = false
    if isBot then
        addedOk = InvServer.BotAddItem(TestTradeBots[src], srcDef.name, giveCount, metaCopy)
    else
        addedOk = AddItem(targetId, srcDef.name, giveCount, metaCopy)
    end

    if not addedOk then
        if fromInv.items[fromKey] then
            fromInv.items[fromKey].count = (fromInv.items[fromKey].count or 0) + giveCount
        else
            fromInv.items[fromKey] = InvServer.MakeSlotItem(srcDef, fromInv.type == 'equipment' and fromKey or tonumber(fromKey), giveCount, metaCopy)
        end
        if fromInv.type == 'stash' then InvDB.SaveStash(fromInv) end
        notify(src, 'Trasferimento fallito: spazio insufficiente.', 'error')
        return { ok = false }
    end

    if srcItem.weapon and GetItemCount(src, srcItem.name) <= 0 then
        TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', src, srcItem.name)
    end

    InvServer.SyncToCoreAndClient(src)

    TriggerClientEvent('arcane_inventory:client:playGiveAnim', src, isBot)
    if not isBot then
        TriggerClientEvent('arcane_inventory:client:playGiveAnim', targetId, false)
    end

    local senderName = InvServer.GetPublicTradeDisplayName(src, false, nil)
    local itemDisplay = srcItem.label or srcDef.label

    if isBot then
        notify(src, ('Hai consegnato %dx %s a %s! (Te lo potrà rioffrire aprendo 🔄 SCAMBIA)'):format(giveCount, itemDisplay, TestTradeBots[src].name), 'success', 4000)
    else
        local targetName = InvServer.GetPublicTradeDisplayName(targetId, false, nil)
        notify(src, ('Hai consegnato %dx %s a %s.'):format(giveCount, itemDisplay, targetName), 'success', 3200)
        notify(targetId, ('Hai ricevuto %dx %s da %s.'):format(giveCount, itemDisplay, senderName), 'success', 3500)
    end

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

local function getSourceInventoryItems(src, isBotOwnerSrc)
    if isBotOwnerSrc then
        local bot = TestTradeBots[isBotOwnerSrc]
        return (bot and bot.items) or {}
    end
    local pState = InvServer.EnsurePlayerLoaded(src)
    return (pState and pState.inventory) or {}
end

local function buildSideOfferPayload(offersList, invItems)
    local out = {}
    local totalW = 0
    for idx, off in ipairs(offersList or {}) do
        local srcIt = invItems[tostring(off.fromSlot)]
        if srcIt and srcIt.name == off.name then
            local c = math.min(off.count, srcIt.count or 1)
            if c > 0 then
                local copy = table.clone(srcIt)
                copy.count = c
                copy.tradeSlot = idx
                copy.sourceSlot = off.fromSlot
                out[tostring(idx)] = copy
                totalW = totalW + ((copy.weight or 0) * c)
            end
        end
    end
    InvServer.AnnotateUsableFlags(out)
    return out, totalW
end

local function buildTradeStateForSide(session, viewerSide)
    local mySide = viewerSide == 'A' and session.A or session.B
    local theirSide = viewerSide == 'A' and session.B or session.A

    local myInv = mySide.isBot and getSourceInventoryItems(nil, session.A.src) or getSourceInventoryItems(mySide.src, nil)
    local theirInv = theirSide.isBot and getSourceInventoryItems(nil, session.A.src) or getSourceInventoryItems(theirSide.src, nil)

    local myOfferItems, myOfferWeight = buildSideOfferPayload(mySide.offers, myInv)
    local theirOfferItems, theirOfferWeight = buildSideOfferPayload(theirSide.offers, theirInv)

    local reservedSlots = {}
    for _, off in ipairs(mySide.offers) do
        local k = tostring(off.fromSlot)
        reservedSlots[k] = (reservedSlots[k] or 0) + off.count
    end

    return {
        tradeId = session.id,
        maxTradeSlots = getTradeMaxSlots(),
        partnerName = theirSide.name,
        partnerIsBot = theirSide.isBot == true,
        myReady = mySide.ready == true,
        theirReady = theirSide.ready == true,
        statusNote = session.statusNote or nil,
        myOffer = {
            items = myOfferItems,
            weight = myOfferWeight,
            currencies = type(mySide.currencies) == 'table' and table.clone(mySide.currencies) or {}
        },
        theirOffer = {
            items = theirOfferItems,
            weight = theirOfferWeight,
            currencies = type(theirSide.currencies) == 'table' and table.clone(theirSide.currencies) or {}
        },
        reservedSlots = reservedSlots,
        player = not mySide.isBot and InvServer.GetFullClientPayload(mySide.src) or nil
    }
end

local function broadcastTradeSession(session, eventName)
    local ev = eventName or 'arcane_inventory:client:tradeUpdated'
    if not session.A.isBot then
        TriggerClientEvent(ev, session.A.src, buildTradeStateForSide(session, 'A'))
    end
    if not session.B.isBot then
        TriggerClientEvent(ev, session.B.src, buildTradeStateForSide(session, 'B'))
    end
end

function CancelTradeSession(tradeId, reason)
    local session = ActiveTrades[tradeId]
    if not session then return end
    ActiveTrades[tradeId] = nil

    if not session.A.isBot then
        PlayerTradeMap[session.A.src] = nil
        TriggerClientEvent('arcane_inventory:client:tradeClosed', session.A.src, {
            completed = false,
            reason = reason,
            player = InvServer.GetFullClientPayload(session.A.src)
        })
        if reason then notify(session.A.src, reason, 'warning', 3200) end
    end

    if not session.B.isBot then
        PlayerTradeMap[session.B.src] = nil
        TriggerClientEvent('arcane_inventory:client:tradeClosed', session.B.src, {
            completed = false,
            reason = reason,
            player = InvServer.GetFullClientPayload(session.B.src)
        })
        if reason then notify(session.B.src, reason, 'warning', 3200) end
    end
end

local function canInventoryReceiveAfterOutgoing(baseInv, maxSlots, maxWeight, outgoingOffers, incomingItems)
    local sim = {}
    for k, it in pairs(baseInv or {}) do
        sim[tostring(k)] = {
            name = it.name,
            count = it.count or 1,
            weight = it.weight or 0,
            stack = it.stack,
            metadata = type(it.metadata) == 'table' and table.clone(it.metadata) or {}
        }
    end

    for _, off in ipairs(outgoingOffers or {}) do
        local k = tostring(off.fromSlot)
        local cur = sim[k]
        if not cur or cur.name ~= off.name or cur.count < off.count then
            return false, 'Oggetti offerti non più presenti nello zaino!'
        end
        cur.count = cur.count - off.count
        if cur.count <= 0 then
            sim[k] = nil
        end
    end

    local simWeight = InvServer.CalculateCurrentWeight(sim)
    local incomingWeight = 0
    for _, inc in ipairs(incomingItems or {}) do
        local def = GetItemDefinition(inc.name)
        incomingWeight = incomingWeight + (((def and def.weight) or inc.weight or 0) * inc.count)
    end
    if (simWeight + incomingWeight) > maxWeight then
        return false, 'peso massimo superato'
    end

    for _, inc in ipairs(incomingItems or {}) do
        local def = GetItemDefinition(inc.name)
        if not def then return false, 'oggetto non valido' end
        local placed = false
        local probe = { name = def.name, stack = def.stack ~= false, metadata = inc.metadata }

        if def.stack ~= false then
            for s = 1, maxSlots do
                local ex = sim[tostring(s)]
                if ex and CanStackItems(ex, probe, def) then
                    ex.count = ex.count + inc.count
                    placed = true
                    break
                end
            end
        end
        if not placed then
            local rem = inc.count
            for s = 1, maxSlots do
                local k = tostring(s)
                if not sim[k] then
                    local put = (def.stack ~= false) and rem or 1
                    sim[k] = {
                        name = def.name,
                        count = put,
                        weight = def.weight or 0,
                        stack = def.stack ~= false,
                        metadata = type(inc.metadata) == 'table' and table.clone(inc.metadata) or {}
                    }
                    rem = rem - put
                    if rem <= 0 then
                        placed = true
                        break
                    end
                end
            end
            if not placed then
                return false, 'slot liberi insufficienti'
            end
        end
    end

    return true, nil
end

local function insertDirectIntoInventoryMap(invMap, maxSlots, itemName, count, metadata)
    local def = GetItemDefinition(itemName)
    if not def then return false end
    local probe = { name = def.name, stack = def.stack ~= false, metadata = metadata }

    if def.stack ~= false then
        for s = 1, maxSlots do
            local ex = invMap[tostring(s)]
            if ex and CanStackItems(ex, probe, def) then
                ex.count = (ex.count or 1) + count
                return true
            end
        end
    end

    local rem = count
    for s = 1, maxSlots do
        local k = tostring(s)
        if not invMap[k] then
            local put = (def.stack ~= false) and rem or 1
            invMap[k] = InvServer.MakeSlotItem(def, s, put, metadata)
            rem = rem - put
            if rem <= 0 then return true end
        end
    end
    return rem <= 0
end

local function executeAtomicTrade(session)
    local sideA = session.A
    local sideB = session.B

    if not InvServer.IsPlayerAliveAndReady(sideA.src) then
        CancelTradeSession(session.id, 'Scambio annullato: giocatore non disponibile.')
        return false
    end
    if not sideB.isBot and not InvServer.IsPlayerAliveAndReady(sideB.src) then
        CancelTradeSession(session.id, 'Scambio annullato: partner non disponibile.')
        return false
    end
    if InvServer.GetDistanceToPartner(sideA.src, sideB.isBot and -1 or sideB.src) > (getTradeMaxDistance() + 0.7) then
        CancelTradeSession(session.id, 'Scambio annullato: vi siete allontanati troppo!')
        return false
    end

    local invA = getSourceInventoryItems(sideA.src, nil)
    local invB = sideB.isBot and getSourceInventoryItems(nil, sideA.src) or getSourceInventoryItems(sideB.src, nil)
    local baseSlots = InvServer.GetBaseMaxSlots()
    local botObj = sideB.isBot and TestTradeBots[sideA.src] or nil
    local maxSlotsA = baseSlots
    local maxWeightA = InvServer.CalculateMaxWeight(sideA.src)
    local maxSlotsB = sideB.isBot and ((botObj and botObj.maxSlots) or baseSlots) or baseSlots
    local maxWeightB = sideB.isBot and ((botObj and botObj.maxWeight) or (InvConfig.BaseMaxWeight or 30000)) or InvServer.CalculateMaxWeight(sideB.src)

    local extractedA = {}
    for _, off in ipairs(sideA.offers) do
        local it = invA[tostring(off.fromSlot)]
        if not it or it.name ~= off.name or (it.count or 0) < off.count then
            session.A.ready = false
            session.B.ready = false
            session.statusNote = '⚠️ Offerta non più valida: riconferma necessaria.'
            broadcastTradeSession(session)
            return false
        end
        extractedA[#extractedA + 1] = {
            fromSlot = off.fromSlot,
            name = it.name,
            label = it.label,
            weapon = it.weapon,
            count = off.count,
            metadata = table.clone(it.metadata or {})
        }
    end

    local extractedB = {}
    for _, off in ipairs(sideB.offers) do
        local it = invB[tostring(off.fromSlot)]
        if not it or it.name ~= off.name or (it.count or 0) < off.count then
            session.A.ready = false
            session.B.ready = false
            session.statusNote = '⚠️ Offerta del partner variata: riconferma necessaria.'
            broadcastTradeSession(session)
            return false
        end
        extractedB[#extractedB + 1] = {
            fromSlot = off.fromSlot,
            name = it.name,
            label = it.label,
            weapon = it.weapon,
            count = off.count,
            metadata = table.clone(it.metadata or {})
        }
    end

    local okA, errA = canInventoryReceiveAfterOutgoing(invA, maxSlotsA, maxWeightA, sideA.offers, extractedB)
    if not okA then
        session.A.ready = false
        session.B.ready = false
        session.statusNote = ('⚠️ %s: %s!'):format(sideA.name, errA)
        broadcastTradeSession(session)
        notify(sideA.src, ('Impossibile completare lo scambio: %s nello zaino!'):format(errA), 'error')
        if not sideB.isBot then notify(sideB.src, ('%s non ha spazio/peso sufficiente (%s).'):format(sideA.name, errA), 'warning') end
        return false
    end

    local okB, errB = canInventoryReceiveAfterOutgoing(invB, maxSlotsB, maxWeightB, sideB.offers, extractedA)
    if not okB then
        session.A.ready = false
        session.B.ready = false
        session.statusNote = ('⚠️ %s: %s!'):format(sideB.name, errB)
        broadcastTradeSession(session)
        notify(sideA.src, ('%s non ha spazio/peso sufficiente (%s).'):format(sideB.name, errB), 'warning')
        if not sideB.isBot then notify(sideB.src, ('Impossibile completare lo scambio: %s nello zaino!'):format(errB), 'error') end
        return false
    end

    local currA = type(sideA.currencies) == 'table' and sideA.currencies or {}
    local currB = type(sideB.currencies) == 'table' and sideB.currencies or {}
    for _, accKey in ipairs(InvServer.GetOrderedCurrencyKeys()) do
        local offerAmtA = math.max(0, math.floor(tonumber(currA[accKey]) or 0))
        if offerAmtA > 0 and InvServer.GetAccountBalance(sideA.src, accKey) < offerAmtA then
            session.A.ready = false
            session.B.ready = false
            session.statusNote = '⚠️ Saldo valuta offerto non più sufficiente: riconferma necessaria.'
            broadcastTradeSession(session)
            notify(sideA.src, 'Non hai più abbastanza valuta per coprire l\'offerta inserita!', 'error')
            return false
        end
        local offerAmtB = math.max(0, math.floor(tonumber(currB[accKey]) or 0))
        if offerAmtB > 0 then
            local balB = sideB.isBot
                and math.max(0, math.floor(tonumber(botObj and botObj.accounts and botObj.accounts[accKey]) or 0))
                or InvServer.GetAccountBalance(sideB.src, accKey)
            if balB < offerAmtB then
                session.A.ready = false
                session.B.ready = false
                session.statusNote = '⚠️ Saldo valuta del partner non più sufficiente: riconferma necessaria.'
                broadcastTradeSession(session)
                return false
            end
        end
    end

    local deductedLog = {}
    local function rollbackCurrencyDeductions()
        for i = #deductedLog, 1, -1 do
            local entry = deductedLog[i]
            if entry.isBot then
                if botObj and botObj.accounts then
                    botObj.accounts[entry.acc] = (tonumber(botObj.accounts[entry.acc]) or 0) + entry.amt
                end
            else
                InvServer.AddAccountBalance(entry.src, entry.acc, entry.amt, 'Ripristino scambio')
            end
        end
    end

    for _, accKey in ipairs(InvServer.GetOrderedCurrencyKeys()) do
        local amtA = math.max(0, math.floor(tonumber(currA[accKey]) or 0))
        if amtA > 0 then
            if not InvServer.RemoveAccountBalance(sideA.src, accKey, amtA, 'Scambio sicuro') then
                rollbackCurrencyDeductions()
                session.A.ready = false
                session.B.ready = false
                broadcastTradeSession(session)
                return false
            end
            deductedLog[#deductedLog + 1] = { src = sideA.src, acc = accKey, amt = amtA, isBot = false }
        end

        local amtB = math.max(0, math.floor(tonumber(currB[accKey]) or 0))
        if amtB > 0 then
            if sideB.isBot then
                botObj.accounts = type(botObj.accounts) == 'table' and botObj.accounts or {}
                botObj.accounts[accKey] = math.max(0, (tonumber(botObj.accounts[accKey]) or 0) - amtB)
                deductedLog[#deductedLog + 1] = { acc = accKey, amt = amtB, isBot = true }
            else
                if not InvServer.RemoveAccountBalance(sideB.src, accKey, amtB, 'Scambio sicuro') then
                    rollbackCurrencyDeductions()
                    session.A.ready = false
                    session.B.ready = false
                    broadcastTradeSession(session)
                    return false
                end
                deductedLog[#deductedLog + 1] = { src = sideB.src, acc = accKey, amt = amtB, isBot = false }
            end
        end
    end

    for _, ex in ipairs(extractedA) do
        local k = tostring(ex.fromSlot)
        local cur = invA[k]
        if cur.count <= ex.count then invA[k] = nil else cur.count = cur.count - ex.count end
    end
    for _, ex in ipairs(extractedB) do
        local k = tostring(ex.fromSlot)
        local cur = invB[k]
        if cur.count <= ex.count then invB[k] = nil else cur.count = cur.count - ex.count end
    end

    local Core = getCore()
    local infoA = Core and Core:GetPlayerInfo(sideA.src) or nil
    local infoB = (not sideB.isBot and Core) and Core:GetPlayerInfo(sideB.src) or nil

    for _, ex in ipairs(extractedB) do
        if infoA and infoA.identifier then
            if ex.metadata.bagStashId then
                local st = PeekPersistentStash(ex.metadata.bagStashId)
                if st then st.owner = infoA.identifier InvDB.SaveStash(st) end
            end
            if ex.metadata.ammoStashId then
                local st = PeekPersistentStash(ex.metadata.ammoStashId)
                if st then st.owner = infoA.identifier InvDB.SaveStash(st) end
            end
        end
        insertDirectIntoInventoryMap(invA, maxSlotsA, ex.name, ex.count, ex.metadata)
    end

    for _, ex in ipairs(extractedA) do
        if infoB and infoB.identifier then
            if ex.metadata.bagStashId then
                local st = PeekPersistentStash(ex.metadata.bagStashId)
                if st then st.owner = infoB.identifier InvDB.SaveStash(st) end
            end
            if ex.metadata.ammoStashId then
                local st = PeekPersistentStash(ex.metadata.ammoStashId)
                if st then st.owner = infoB.identifier InvDB.SaveStash(st) end
            end
        end
        insertDirectIntoInventoryMap(invB, maxSlotsB, ex.name, ex.count, ex.metadata)
    end

    for _, accKey in ipairs(InvServer.GetOrderedCurrencyKeys()) do
        local amtFromB = math.max(0, math.floor(tonumber(currB[accKey]) or 0))
        if amtFromB > 0 then
            InvServer.AddAccountBalance(sideA.src, accKey, amtFromB, 'Scambio sicuro')
        end
        local amtFromA = math.max(0, math.floor(tonumber(currA[accKey]) or 0))
        if amtFromA > 0 then
            if sideB.isBot then
                if botObj then
                    botObj.accounts = type(botObj.accounts) == 'table' and botObj.accounts or {}
                    botObj.accounts[accKey] = (tonumber(botObj.accounts[accKey]) or 0) + amtFromA
                end
            else
                InvServer.AddAccountBalance(sideB.src, accKey, amtFromA, 'Scambio sicuro')
            end
        end
    end

    for _, ex in ipairs(extractedA) do
        if ex.weapon and GetItemCount(sideA.src, ex.name) <= 0 then
            TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', sideA.src, ex.name)
        end
    end
    if not sideB.isBot then
        for _, ex in ipairs(extractedB) do
            if ex.weapon and GetItemCount(sideB.src, ex.name) <= 0 then
                TriggerClientEvent('arcane_inventory:client:disarmIfWeapon', sideB.src, ex.name)
            end
        end
    end

    ActiveTrades[session.id] = nil
    PlayerTradeMap[sideA.src] = nil
    InvServer.SyncToCoreAndClient(sideA.src)

    TriggerClientEvent('arcane_inventory:client:playGiveAnim', sideA.src, sideB.isBot)
    TriggerClientEvent('arcane_inventory:client:tradeClosed', sideA.src, {
        completed = true,
        player = InvServer.GetFullClientPayload(sideA.src)
    })
    notify(sideA.src, ('Scambio completato con successo con %s!'):format(sideB.name), 'success', 3800)

    if not sideB.isBot then
        PlayerTradeMap[sideB.src] = nil
        InvServer.SyncToCoreAndClient(sideB.src)
        TriggerClientEvent('arcane_inventory:client:playGiveAnim', sideB.src, false)
        TriggerClientEvent('arcane_inventory:client:tradeClosed', sideB.src, {
            completed = true,
            player = InvServer.GetFullClientPayload(sideB.src)
        })
        notify(sideB.src, ('Scambio completato con successo con %s!'):format(sideA.name), 'success', 3800)
    end

    return true
end

local function scheduleBotAutoOfferAndReady(tradeId, mode)
    CreateThread(function()
        if mode == 'populate' then
            Wait(900)
            local session = ActiveTrades[tradeId]
            if not session or not session.B.isBot then return end
            local bot = TestTradeBots[session.A.src]
            if not bot then return end

            session.B.offers = {}
            session.B.currencies = {}
            local botCash = math.max(0, math.floor(tonumber(bot.accounts and bot.accounts.cash) or 0))
            if botCash > 0 and InvServer.GetCurrencyConfig('cash') then
                session.B.currencies.cash = math.min(150, botCash)
            end
            local added = 0
            for s = 1, (bot.maxSlots or InvServer.GetBaseMaxSlots()) do
                local it = bot.items[tostring(s)]
                if it and (it.count or 0) > 0 then
                    session.B.offers[#session.B.offers + 1] = {
                        fromSlot = s,
                        name = it.name,
                        count = math.min(it.count, it.category == 'ammo' and 20 or 2)
                    }
                    added = added + 1
                    if added >= 2 then break end
                end
            end
            session.A.ready = false
            session.B.ready = false
            session.statusNote = '🧪 Il Bot ha inserito la sua offerta! Clicca "CONFERMA OFFERTA" quando sei pronto.'
            broadcastTradeSession(session)
        elseif mode == 'auto_ready' then
            Wait(1200)
            local session = ActiveTrades[tradeId]
            if not session or not session.B.isBot then return end
            if session.A.ready and not session.B.ready then
                session.B.ready = true
                broadcastTradeSession(session)
                Wait(450)
                if ActiveTrades[tradeId] and session.A.ready and session.B.ready then
                    executeAtomicTrade(session)
                end
            end
        end
    end)
end

local function startBilateralTradeSession(srcA, targetId)
    local nameA = InvServer.GetPublicTradeDisplayName(srcA, false, nil)

    local isBot = (targetId == -1)
    local nameB
    if isBot then
        local bot = TestTradeBots[srcA]
        if not bot or not bot.active then return false end
        nameB = bot.name
    else
        nameB = InvServer.GetPublicTradeDisplayName(targetId, false, nil)
    end

    tradeSeq = tradeSeq + 1
    local tradeId = ('trade_%d_%d'):format(tradeSeq, os.time() % 10000)

    local session = {
        id = tradeId,
        A = { src = srcA, name = nameA, isBot = false, offers = {}, currencies = {}, ready = false },
        B = { src = targetId, name = nameB, isBot = isBot, offers = {}, currencies = {}, ready = false },
        statusNote = isBot and '🧪 Connesso al Bot di Test: il Bot sta preparando la sua offerta...' or nil
    }

    ActiveTrades[tradeId] = session
    PlayerTradeMap[srcA] = tradeId
    ActiveSearches[srcA] = nil
    if not isBot then
        PlayerTradeMap[targetId] = tradeId
        ActiveSearches[targetId] = nil
    end

    broadcastTradeSession(session, 'arcane_inventory:client:tradeOpened')

    if isBot then
        scheduleBotAutoOfferAndReady(tradeId, 'populate')
    end
    return true
end

lib.callback.register('arcane_inventory:requestTrade', function(src, targetId)
    targetId = tonumber(targetId)
    if not targetId or targetId == src then return { ok = false } end
    if not InvServer.IsPlayerAliveAndReady(src) then return { ok = false } end

    if PlayerTradeMap[src] then
        notify(src, 'Hai già uno scambio aperto!', 'error')
        return { ok = false }
    end

    local maxDist = getTradeMaxDistance()
    if InvServer.GetDistanceToPartner(src, targetId) > maxDist then
        notify(src, 'Il giocatore è troppo lontano per avviare uno scambio.', 'error')
        return { ok = false }
    end

    if targetId == -1 then
        if not (TestTradeBots[src] and TestTradeBots[src].active) then
            notify(src, 'Il Bot di test non è attivo.', 'error')
            return { ok = false }
        end
        notify(src, 'Richiesta inviata al Bot di test...', 'inform', 1500)
        CreateThread(function()
            Wait(1100)
            if not PlayerTradeMap[src] and TestTradeBots[src] and TestTradeBots[src].active then
                startBilateralTradeSession(src, -1)
            end
        end)
        return { ok = true, pending = true }
    end

    if not InvServer.IsPlayerAliveAndReady(targetId) or PlayerTradeMap[targetId] then
        notify(src, 'Il giocatore è già impegnato in un altro scambio o non è disponibile.', 'warning')
        return { ok = false }
    end

    local senderName = InvServer.GetPublicTradeDisplayName(src, false, nil)

    PendingInvites[targetId] = {
        fromSrc = src,
        expiresAt = os.time() + 18
    }

    notify(src, 'Richiesta di scambio inviata! In attesa di risposta...', 'inform', 3500)

    CreateThread(function()
        local accepted = lib.callback.await('arcane_inventory:client:promptTradeInvite', targetId, senderName)
        local inv = PendingInvites[targetId]
        if not inv or inv.fromSrc ~= src then return end
        PendingInvites[targetId] = nil

        if not accepted then
            notify(src, 'La tua richiesta di scambio è stata rifiutata.', 'warning', 3000)
            return
        end

        if PlayerTradeMap[src] or PlayerTradeMap[targetId] then return end
        if InvServer.GetDistanceToPartner(src, targetId) > maxDist then
            notify(src, 'Troppo lontani per avviare lo scambio!', 'error')
            notify(targetId, 'Troppo lontani per avviare lo scambio!', 'error')
            return
        end

        startBilateralTradeSession(src, targetId)
    end)

    return { ok = true, pending = true }
end)

lib.callback.register('arcane_inventory:updateTradeOffer', function(src, data)
    local tradeId = PlayerTradeMap[src]
    local session = tradeId and ActiveTrades[tradeId] or nil
    if not session or type(data) ~= 'table' then return { ok = false } end

    local side = (session.A.src == src) and session.A or ((not session.B.isBot and session.B.src == src) and session.B or nil)
    if not side then return { ok = false } end

    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState then return { ok = false } end

    local action = tostring(data.action or '')
    local maxTradeSlots = getTradeMaxSlots()

    if action == 'add' then
        local fromSlot = math.floor(tonumber(data.fromSlot) or 0)
        local invItem = pState.inventory[tostring(fromSlot)]
        if not invItem or (invItem.count or 0) <= 0 then return { ok = false } end
        if InvServer.IsItemLocked(invItem) then
            notify(src, '🔒 Oggetto bloccato nei preferiti! Sbloccalo prima di offrirlo nello scambio.', 'warning')
            return { ok = false }
        end

        local existingIdx = nil
        local alreadyOffered = 0
        for idx, off in ipairs(side.offers) do
            if off.fromSlot == fromSlot then
                existingIdx = idx
                alreadyOffered = off.count
                break
            end
        end

        local availableRem = (invItem.count or 1) - alreadyOffered
        if availableRem <= 0 then
            notify(src, 'Hai già inserito tutta la quantità disponibile di questo slot nell\'offerta.', 'inform', 2200)
            return { ok = false }
        end

        local addCount = math.min(availableRem, math.max(1, math.floor(tonumber(data.count) or availableRem)))
        if existingIdx then
            side.offers[existingIdx].count = side.offers[existingIdx].count + addCount
        else
            if #side.offers >= maxTradeSlots then
                notify(src, ('Puoi offrire al massimo %d slot per volta!'):format(maxTradeSlots), 'warning')
                return { ok = false }
            end
            side.offers[#side.offers + 1] = {
                fromSlot = fromSlot,
                name = invItem.name,
                count = addCount
            }
        end

        session.A.ready = false
        session.B.ready = false
        session.statusNote = '🔄 Offerta aggiornata — entrambi devono confermare.'
        broadcastTradeSession(session)
        return { ok = true }

    elseif action == 'remove' then
        local tradeSlot = math.floor(tonumber(data.tradeSlot) or 0)
        local curOff = side.offers[tradeSlot]
        if not curOff then return { ok = false } end

        local remCount = tonumber(data.count) and math.max(1, math.floor(tonumber(data.count))) or curOff.count
        if remCount < curOff.count then
            curOff.count = curOff.count - remCount
        else
            table.remove(side.offers, tradeSlot)
        end

        session.A.ready = false
        session.B.ready = false
        session.statusNote = '🔄 Un oggetto è stato rimosso/ridotto dall\'offerta — riconferma richiesta!'
        broadcastTradeSession(session)
        return { ok = true }

    elseif action == 'set_currency' then
        local accountKey = tostring(data.account or '')
        local cCfg = InvServer.GetCurrencyConfig(accountKey)
        if not cCfg or cCfg.allowTrade == false then
            notify(src, 'Questa valuta non può essere inserita nello scambio.', 'error')
            return { ok = false }
        end
        local maxAvail = InvServer.GetAccountBalance(src, accountKey)
        local wantAmt = math.max(0, math.min(maxAvail, math.floor(tonumber(data.amount) or 0)))
        side.currencies = type(side.currencies) == 'table' and side.currencies or {}
        if (tonumber(side.currencies[accountKey]) or 0) == wantAmt then
            return { ok = true }
        end
        side.currencies[accountKey] = wantAmt > 0 and wantAmt or nil
        session.A.ready = false
        session.B.ready = false
        session.statusNote = ('🔄 Offerta valuta (%s) aggiornata — entrambi devono confermare.'):format(cCfg.label or accountKey)
        broadcastTradeSession(session)
        return { ok = true }

    elseif action == 'clear' then
        side.offers = {}
        side.currencies = {}
        session.A.ready = false
        session.B.ready = false
        session.statusNote = '🔄 Offerta svuotata — riconferma richiesta.'
        broadcastTradeSession(session)
        return { ok = true }
    end

    return { ok = false }
end)

lib.callback.register('arcane_inventory:setTradeReady', function(src, readyState)
    local tradeId = PlayerTradeMap[src]
    local session = tradeId and ActiveTrades[tradeId] or nil
    if not session then return { ok = false } end

    local side = (session.A.src == src) and session.A or ((not session.B.isBot and session.B.src == src) and session.B or nil)
    if not side then return { ok = false } end

    side.ready = (readyState == true)
    session.statusNote = nil
    broadcastTradeSession(session)

    if session.A.ready and session.B.ready then
        executeAtomicTrade(session)
    elseif session.B.isBot and session.A.ready and not session.B.ready then
        scheduleBotAutoOfferAndReady(tradeId, 'auto_ready')
    end

    return { ok = true }
end)

lib.callback.register('arcane_inventory:cancelTrade', function(src)
    local tradeId = PlayerTradeMap[src]
    if tradeId then
        CancelTradeSession(tradeId, 'Scambio annullato.')
    end
    return { ok = true }
end)

AddEventHandler('playerDropped', function()
    local src = source
    TestTradeBots[src] = nil
    PendingInvites[src] = nil
    ActiveSearches[src] = nil
    for searcherId, sess in pairs(ActiveSearches) do
        if sess and sess.targetId == src then
            ActiveSearches[searcherId] = nil
            TriggerClientEvent('arcane_inventory:client:forceCloseSearch', searcherId, 'Il soggetto perquisito si è disconnesso.')
        end
    end
    if PlayerTradeMap[src] then
        CancelTradeSession(PlayerTradeMap[src], 'Scambio annullato: l\'altro giocatore si è disconnesso.')
    end
end)
