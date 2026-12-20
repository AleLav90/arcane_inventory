InvClient = InvClient or {}
InvClient.Trade = {}

local tradeUiActive = false
local tradeOpenedStandaloneFocus = false
local testBotPed = nil
local testBotName = '🧪 [BOT TEST] Sconosciuto [#BOT]'
local testBotPose = 'handsup'
local highlightedTargetId = nil
local highlightThreadRunning = false
local activeSearchTargetId = nil
local handsUpActive = false

local function drawBot3DText(coords, text)
    local onScreen, sx, sy = World3dToScreen2d(coords.x, coords.y, coords.z)
    if not onScreen then return end
    SetTextScale(0.34, 0.34)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(52, 211, 153, 240)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(InvLocale.prompt(text))
    EndTextCommandDisplayText(sx, sy)
end

local function resolveTargetPedById(targetId)
    if targetId == nil then return nil end
    local numId = tonumber(targetId)
    if not numId then return nil end

    if numId == -1 then
        if testBotPed and DoesEntityExist(testBotPed) then
            return testBotPed
        end
        return nil
    end

    local ply = GetPlayerFromServerId(numId)
    if ply and ply ~= -1 and ply ~= PlayerId() then
        local ped = GetPlayerPed(ply)
        if ped and ped > 0 and DoesEntityExist(ped) then
            return ped
        end
    end
    return nil
end

local function computeRelativeDirectionLabel(myPed, targetPed)
    if not myPed or not targetPed or not DoesEntityExist(myPed) or not DoesEntityExist(targetPed) then
        return 'Vicino'
    end
    local tc = GetEntityCoords(targetPed)
    local off = GetOffsetFromEntityGivenWorldCoords(myPed, tc.x, tc.y, tc.z)
    if off.y >= 0.0 and math.abs(off.x) <= (off.y * 0.90 + 0.15) then
        return 'Davanti'
    elseif off.y < 0.0 and math.abs(off.x) <= (math.abs(off.y) * 0.90 + 0.15) then
        return 'Dietro'
    elseif off.x > 0.0 then
        return 'A destra'
    else
        return 'A sinistra'
    end
end

if not InvConfig.DeathAndSearch or InvConfig.DeathAndSearch.EnableBuiltinHandsUpKey ~= false then
    local handsKey = (InvConfig.DeathAndSearch and InvConfig.DeathAndSearch.HandsUpKey) or 'X'
    RegisterCommand('+arcane_handsup', function()
        local ped = PlayerPedId()
        if not ped or IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) then return end
        if LocalPlayer.state['arcane:isDead'] then return end

        handsUpActive = not handsUpActive
        LocalPlayer.state:set('handsup', handsUpActive, true)

        if handsUpActive then
            if lib.requestAnimDict('missminuteman_1ig_2', 2000) then
                TaskPlayAnim(ped, 'missminuteman_1ig_2', 'handsup_base', 8.0, -8.0, -1, 49, 0.0, false, false, false)
                RemoveAnimDict('missminuteman_1ig_2')
            end
            CreateThread(function()
                while handsUpActive do
                    local myPed = PlayerPedId()
                    if IsEntityDead(myPed) or LocalPlayer.state['arcane:isDead'] or IsPedInAnyVehicle(myPed, false) then
                        handsUpActive = false
                        LocalPlayer.state:set('handsup', false, true)
                        break
                    end
                    DisablePlayerFiring(PlayerId(), true)
                    DisableControlAction(0, 24, true)
                    DisableControlAction(0, 25, true)
                    Wait(0)
                end
            end)
        else
            ClearPedSecondaryTask(ped)
        end
    end, false)
    RegisterCommand('-arcane_handsup', function() end, false)
    RegisterKeyMapping('+arcane_handsup', InvLocale.text('Alza / Abbassa le Mani (RP)'), 'keyboard', handsKey)
end

local function detectTargetSearchableState(targetId, tPed)
    local ds = InvConfig.DeathAndSearch or {}
    if ds.EnableDirectSearch == false then return nil end
    if not tPed or not DoesEntityExist(tPed) then return nil end

    if targetId == -1 then
        if testBotPose == 'dead' and ds.AllowSearchWhenDownedOrDead ~= false then
            return 'downed'
        elseif testBotPose == 'handsup' and ds.AllowSearchWhenHandsUp ~= false then
            return 'handsup'
        end
        return nil
    end

    local pBag = Player(targetId) and Player(targetId).state

    if ds.AllowSearchWhenDownedOrDead ~= false then
        local isDown = IsEntityDead(tPed)
            or IsPedDeadOrDying(tPed, true)
            or (pBag and (pBag['arcane:isDead'] == true or pBag.isDead == true or pBag.inlaststand == true))
            or IsEntityPlayingAnim(tPed, 'dead', 'dead_a', 3)
            or IsEntityPlayingAnim(tPed, 'combat@damage@writhe', 'writhe_loop', 3)
        if isDown then
            return 'downed'
        end
    end

    if ds.AllowSearchWhenCuffed ~= false then
        local isCuffed = IsPedCuffed(tPed)
            or (pBag and (pBag.isCuffed == true or pBag.ishandcuffed == true or pBag.handcuffed == true))
            or IsEntityPlayingAnim(tPed, 'mp_arresting', 'idle', 3)
            or IsEntityPlayingAnim(tPed, 'anim@move_m@prisoner_cuffed', 'idle', 3)
        if isCuffed then
            return 'cuffed'
        end
    end

    if ds.AllowSearchWhenHandsUp ~= false then
        local isHands = (pBag and pBag.handsup == true)
            or IsEntityPlayingAnim(tPed, 'missminuteman_1ig_2', 'handsup_base', 3)
            or IsEntityPlayingAnim(tPed, 'random@mugging3', 'handsup_standing_base', 3)
            or IsEntityPlayingAnim(tPed, 'mp_am_hold_up', 'handsup_base', 3)
        if isHands then
            return 'handsup'
        end
    end

    return nil
end

function InvClient.Trade.GetNearestSearchablePlayerCandidate(pCoords)
    local ds = InvConfig.DeathAndSearch or {}
    if ds.EnableDirectSearch == false then return nil end

    local maxD = tonumber(ds.SearchDistance) or 2.6
    local best = nil

    if testBotPed and DoesEntityExist(testBotPed) then
        local bc = GetEntityCoords(testBotPed)
        local d = #(pCoords - bc)
        if d <= maxD then
            local st = detectTargetSearchableState(-1, testBotPed)
            if st then
                best = { targetId = -1, dist = d, coords = bc, state = st }
            end
        end
    end

    for _, ply in ipairs(GetActivePlayers()) do
        if ply ~= PlayerId() then
            local tPed = GetPlayerPed(ply)
            if tPed and tPed > 0 and DoesEntityExist(tPed) and not IsPedInAnyVehicle(tPed, false) then
                local tc = GetEntityCoords(tPed)
                local d = #(pCoords - tc)
                if d <= maxD and (not best or d < best.dist) then
                    local srvId = GetPlayerServerId(ply)
                    local st = detectTargetSearchableState(srvId, tPed)
                    if st then
                        best = { targetId = srvId, dist = d, coords = tc, state = st }
                    end
                end
            end
        end
    end

    return best
end

function InvClient.Trade.TriggerDirectPlayerSearch(targetId, stateHint)
    local ds = InvConfig.DeathAndSearch or {}
    local tPed = resolveTargetPedById(targetId)
    local curState = detectTargetSearchableState(targetId, tPed) or stateHint
    if not tPed or not curState then
        InvLocale.notify({
            title = 'Perquisizione',
            description = 'Puoi perquisire solo soggetti feriti a terra, ammanettati o con le mani alzate!',
            type = 'warning'
        })
        return false
    end

    if curState == 'handsup' and ds.RequireWeaponForHandsUpSearch == true then
        local myWep = GetSelectedPedWeapon(PlayerPedId())
        if not myWep or myWep == `WEAPON_UNARMED` then
            InvLocale.notify({
                title = 'Perquisizione RP',
                description = 'Devi impugnare un\'arma per perquisire un soggetto a mani alzate!',
                type = 'error'
            })
            return true
        end
    end

    local durMs = math.max(800, tonumber(ds.SearchProgressMs) or 2400)
    if InvClient.SetExternalBusy then
        InvClient.SetExternalBusy(true, durMs + 2000)
    end

    local animDict = curState == 'downed' and 'amb@medic@standing@tendtodead@idle_a' or 'amb@prop_human_bum_bin@base'
    local animClip = curState == 'downed' and 'idle_a' or 'base'
    local barLabel = curState == 'downed' and 'Perquisendo corpo ed equipaggiamento...' or 'Perquisendo il soggetto...'

    local completed = lib.progressBar({
        duration = durMs,
        label = InvLocale.text(barLabel),
        useWhileDead = false,
        canCancel = true,
        disable = { move = true, car = true, combat = true },
        anim = { dict = animDict, clip = animClip }
    })

    if not completed then
        if InvClient.SetExternalBusy then InvClient.SetExternalBusy(false) end
        return true
    end

    local rePed = resolveTargetPedById(targetId)
    local reState = detectTargetSearchableState(targetId, rePed)
    if not rePed or not reState or #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(rePed)) > ((tonumber(ds.SearchDistance) or 2.6) + 0.8) then
        if InvClient.SetExternalBusy then InvClient.SetExternalBusy(false) end
        InvLocale.notify({
            title = 'Perquisizione Fallita',
            description = 'Il soggetto si è allontanato o ha abbassato le mani!',
            type = 'error'
        })
        return true
    end

    local res = lib.callback.await('arcane_inventory:beginPlayerSearch', false, {
        targetId = targetId,
        clientState = reState
    })

    if not res or not res.ok or not res.containerId then
        if InvClient.SetExternalBusy then InvClient.SetExternalBusy(false) end
        return true
    end

    local opened = InvClient.OpenInventory(res.containerId, nil, { allowWhileBusy = true })
    if opened then
        activeSearchTargetId = targetId
        CreateThread(function()
            local limitDist = (tonumber(ds.SearchDistance) or 2.6) + 0.9
            while activeSearchTargetId == targetId and InvClient.IsInventoryOpen and InvClient.IsInventoryOpen() do
                Wait(350)
                local checkPed = resolveTargetPedById(targetId)
                local checkSt = detectTargetSearchableState(targetId, checkPed)
                local distOk = checkPed and (#(GetEntityCoords(PlayerPedId()) - GetEntityCoords(checkPed)) <= limitDist)
                if not distOk or not checkSt then
                    activeSearchTargetId = nil
                    InvClient.CloseInventory()
                    InvLocale.notify({
                        title = 'Perquisizione Interrotta',
                        description = 'Il soggetto non è più perquisibile o si è allontanato.',
                        type = 'warning'
                    })
                    break
                end
            end
        end)
    else
        if InvClient.SetExternalBusy then InvClient.SetExternalBusy(false) end
    end

    return true
end

RegisterNetEvent('arcane_inventory:client:forceCloseSearch', function(reason)
    if activeSearchTargetId ~= nil then
        activeSearchTargetId = nil
        if InvClient.CloseInventory then
            InvClient.CloseInventory()
        end
        if reason then
            InvLocale.notify({ title = 'Perquisizione', description = reason, type = 'warning' })
        end
    end
end)

AddEventHandler('arcane:client:inventoryClosed', function()
    if activeSearchTargetId ~= nil then
        activeSearchTargetId = nil
        TriggerServerEvent('arcane_inventory:server:endPlayerSearch')
    end
end)

local function quickSearchCommand()
    if InvClient.IsBusy and InvClient.IsBusy() then return end
    local cand = InvClient.Trade.GetNearestSearchablePlayerCandidate(GetEntityCoords(PlayerPedId()))
    if not cand then
        InvLocale.notify({
            title = 'Perquisizione RP',
            description = 'Nessun soggetto perquisibile vicino (deve essere ferito a terra, ammanettato o con le mani alzate [X]).',
            type = 'warning',
            duration = 4000
        })
        return
    end
    InvClient.Trade.TriggerDirectPlayerSearch(cand.targetId, cand.state)
end

RegisterCommand('perquisisci', quickSearchCommand, false)
RegisterCommand('search', quickSearchCommand, false)

local function setHighlightedTradeTarget(targetId)
    highlightedTargetId = targetId ~= nil and tonumber(targetId) or nil
    if highlightedTargetId == nil or highlightThreadRunning then return end

    highlightThreadRunning = true
    CreateThread(function()
        while highlightedTargetId ~= nil do
            local tPed = resolveTargetPedById(highlightedTargetId)
            if tPed then
                local headPos = GetPedBoneCoords(tPed, 31086, 0.0, 0.0, 0.0)
                local footPos = GetEntityCoords(tPed)
                DrawMarker(
                    2,
                    headPos.x, headPos.y, headPos.z + 0.42,
                    0.0, 0.0, 0.0,
                    0.0, 180.0, 0.0,
                    0.22, 0.22, 0.22,
                    16, 185, 129, 235,
                    true, true, 2, false, nil, nil, false
                )
                DrawMarker(
                    25,
                    footPos.x, footPos.y, footPos.z - 0.94,
                    0.0, 0.0, 0.0,
                    0.0, 0.0, 0.0,
                    0.85, 0.85, 0.85,
                    16, 185, 129, 195,
                    false, false, 2, false, nil, nil, false
                )
                drawBot3DText(vec3(headPos.x, headPos.y, headPos.z + 0.62), ('🎯 SELEZIONATO [#%s]'):format(highlightedTargetId == -1 and 'BOT' or tostring(highlightedTargetId)))
            end
            Wait(0)
        end
        highlightThreadRunning = false
    end)
end

local function applyPoseToTestBot(ped, pose)
    if not ped or not DoesEntityExist(ped) then return end
    testBotPose = pose or 'handsup'
    ClearPedTasksImmediately(ped)

    if testBotPose == 'dead' then
        if lib.requestAnimDict('dead', 2000) then
            TaskPlayAnim(ped, 'dead', 'dead_a', 8.0, -8.0, -1, 1, 0.0, false, false, false)
            RemoveAnimDict('dead')
        end
    elseif testBotPose == 'handsup' then
        if lib.requestAnimDict('missminuteman_1ig_2', 2000) then
            TaskPlayAnim(ped, 'missminuteman_1ig_2', 'handsup_base', 8.0, -8.0, -1, 49, 0.0, false, false, false)
            RemoveAnimDict('missminuteman_1ig_2')
        end
    end
end

local function deleteTestBotPed()
    if highlightedTargetId == -1 then
        setHighlightedTradeTarget(nil)
    end
    if testBotPed and DoesEntityExist(testBotPed) then
        DeleteEntity(testBotPed)
    end
    testBotPed = nil
end

RegisterNetEvent('arcane_inventory:client:spawnTradeTestBot', function(coords, label, pose)
    deleteTestBotPed()
    testBotName = label or '🧪 [BOT TEST] Sconosciuto [#BOT]'
    testBotPose = pose or 'handsup'
    local model = `s_m_y_ammucity_01`
    if not lib.requestModel(model, 4000) then
        model = `a_m_m_skater_01`
        lib.requestModel(model, 4000)
    end

    local ped = CreatePed(4, model, coords.x, coords.y, coords.z - 1.0, coords.w or 0.0, false, true)
    SetEntityAsMissionEntity(ped, true, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetModelAsNoLongerNeeded(model)
    testBotPed = ped

    applyPoseToTestBot(ped, testBotPose)

    CreateThread(function()
        while testBotPed == ped and DoesEntityExist(ped) do
            local pCoords = GetEntityCoords(PlayerPedId())
            local bCoords = GetEntityCoords(ped)
            local dist = #(pCoords - bCoords)
            if dist < 10.0 and highlightedTargetId ~= -1 then
                local poseSub = testBotPose == 'dead'
                    and ('~r~[' .. InvLocale.text('A TERRA') .. '] ~w~' .. InvLocale.text('Premi [TAB] per Perquisire Stile Tarkov'))
                    or (testBotPose == 'handsup'
                        and ('~y~[' .. InvLocale.text('MANI IN ALTO') .. '] ~w~' .. InvLocale.text('Premi [TAB] per Perquisire o Scambiare'))
                        or ('~w~' .. InvLocale.text('Apri [TAB] per Dare Oggetti o Scambiare')))
                drawBot3DText(vec3(bCoords.x, bCoords.y, bCoords.z + 1.06), testBotName)
                drawBot3DText(vec3(bCoords.x, bCoords.y, bCoords.z + 0.92), poseSub)
                Wait(0)
            elseif dist < 10.0 then
                Wait(100)
            else
                Wait(500)
            end
        end
    end)
end)

RegisterNetEvent('arcane_inventory:client:setTradeTestBotPose', function(pose)
    if testBotPed and DoesEntityExist(testBotPed) then
        applyPoseToTestBot(testBotPed, pose)
    end
end)

RegisterNetEvent('arcane_inventory:client:despawnTradeTestBot', function()
    deleteTestBotPed()
end)

AddEventHandler('onResourceStop', function(resName)
    if resName ~= GetCurrentResourceName() then return end
    setHighlightedTradeTarget(nil)
    deleteTestBotPed()
end)

RegisterNetEvent('arcane_inventory:client:playGiveAnim', function(withBot)
    local dict = 'mp_common'
    if lib.requestAnimDict(dict, 2000) then
        TaskPlayAnim(PlayerPedId(), dict, 'givetake1_a', 8.0, -8.0, 1600, 48, 0.0, false, false, false)
        if withBot and testBotPed and DoesEntityExist(testBotPed) and testBotPose ~= 'dead' then
            TaskPlayAnim(testBotPed, dict, 'givetake1_a', 8.0, -8.0, 1600, 48, 0.0, false, false, false)
            SetTimeout(1700, function()
                if testBotPed and DoesEntityExist(testBotPed) and testBotPose == 'handsup' then
                    applyPoseToTestBot(testBotPed, 'handsup')
                end
            end)
        end
        RemoveAnimDict(dict)
    end
end)

lib.callback.register('arcane_inventory:client:promptTradeInvite', function(senderName)
    local res = lib.alertDialog({
        header = InvLocale.text('🔄 Richiesta di Scambio Sicuro'),
        content = ('**' .. InvLocale.text('%s** vuole avviare uno scambio sicuro di oggetti con te.') .. '\n\n' .. InvLocale.text('Vuoi accettare e aprire il tavolo di scambio?')):format(senderName or InvLocale.text('Uno sconosciuto vicino')),
        centered = true,
        cancel = true,
        labels = {
            confirm = InvLocale.text('Accetta Scambio'),
            cancel = InvLocale.text('Rifiuta')
        }
    })
    return res == 'confirm'
end)

local function buildEnrichedNearbyPlayersList()
    local candidates = {}
    for _, ply in ipairs(GetActivePlayers()) do
        if ply ~= PlayerId() then
            candidates[#candidates + 1] = GetPlayerServerId(ply)
        end
    end
    local list = lib.callback.await('arcane_inventory:getNearbyPlayersInfo', false, candidates) or {}
    local myPed = PlayerPedId()
    for _, entry in ipairs(list) do
        local tPed = resolveTargetPedById(entry.id)
        entry.dir = computeRelativeDirectionLabel(myPed, tPed)
        if not entry.isTestBot and tPed and GetPedDrawableVariation(tPed, 1) > 0 then
            entry.isMasked = true
        end
    end
    return list
end

local function quickTradeCommand()
    local nearby = buildEnrichedNearbyPlayersList()
    if #nearby == 0 then
        InvLocale.notify({
            title = 'Scambio',
            description = 'Nessun giocatore nelle vicinanze (entro 3.5m). Se sei admin puoi usare /tradetest per provare da solo!',
            type = 'warning',
            duration = 4000
        })
        return
    end

    if #nearby == 1 then
        lib.callback.await('arcane_inventory:requestTrade', false, nearby[1].id)
        return
    end

    setHighlightedTradeTarget(nearby[1].id)
    local opts = {}
    for _, pl in ipairs(nearby) do
        opts[#opts + 1] = {
            title = pl.name,
            description = InvLocale.text('Posizione: %s • Distanza: %sm'):format(InvLocale.text(pl.dir or 'Vicino'), tostring(pl.dist)),
            icon = pl.isMasked and 'mask' or 'user',
            onSelect = function()
                setHighlightedTradeTarget(nil)
                lib.callback.await('arcane_inventory:requestTrade', false, pl.id)
            end
        }
    end
    lib.registerContext({
        id = 'arcane_trade_target_picker',
        title = InvLocale.text('🔄 Scegli con chi Scambiare'),
        onExit = function()
            setHighlightedTradeTarget(nil)
        end,
        options = opts
    })
    lib.showContext('arcane_trade_target_picker')
end

RegisterCommand('scambia', quickTradeCommand, false)
RegisterCommand('trade', quickTradeCommand, false)

RegisterNetEvent('arcane_inventory:client:tradeOpened', function(tradePayload)
    setHighlightedTradeTarget(nil)
    tradeUiActive = true
    if tradePayload and tradePayload.player and InvClient.ApplyServerPlayerSync then
        InvClient.ApplyServerPlayerSync(tradePayload.player)
    end
    if not (InvClient.IsInventoryOpen and InvClient.IsInventoryOpen()) then
        tradeOpenedStandaloneFocus = true
        SetNuiFocus(true, true)
    else
        tradeOpenedStandaloneFocus = false
    end
    SendNUIMessage({
        action = 'tradeOpened',
        trade = tradePayload
    })
end)

RegisterNetEvent('arcane_inventory:client:tradeUpdated', function(tradePayload)
    if not tradeUiActive then return end
    if tradePayload and tradePayload.player and InvClient.ApplyServerPlayerSync then
        InvClient.ApplyServerPlayerSync(tradePayload.player)
    end
    SendNUIMessage({
        action = 'tradeUpdated',
        trade = tradePayload
    })
end)

RegisterNetEvent('arcane_inventory:client:tradeClosed', function(closeData)
    setHighlightedTradeTarget(nil)
    local wasActive = tradeUiActive
    tradeUiActive = false

    if closeData and closeData.player and InvClient.ApplyServerPlayerSync then
        InvClient.ApplyServerPlayerSync(closeData.player)
    end

    if tradeOpenedStandaloneFocus and not (InvClient.IsInventoryOpen and InvClient.IsInventoryOpen()) then
        SetNuiFocus(false, false)
    end
    tradeOpenedStandaloneFocus = false

    if wasActive then
        SendNUIMessage({
            action = 'tradeClosed',
            completed = closeData and closeData.completed == true,
            player = closeData and closeData.player or nil
        })
    end
end)

function InvClient.Trade.OnInventoryForcedClose()
    setHighlightedTradeTarget(nil)
    if activeSearchTargetId ~= nil then
        activeSearchTargetId = nil
        TriggerServerEvent('arcane_inventory:server:endPlayerSearch')
    end
    if tradeUiActive then
        tradeUiActive = false
        tradeOpenedStandaloneFocus = false
        CreateThread(function()
            lib.callback.await('arcane_inventory:cancelTrade', false)
        end)
    end
end

RegisterNUICallback('getNearbyPlayers', function(_, cb)
    local list = buildEnrichedNearbyPlayersList()
    cb({ ok = true, players = list })
end)

RegisterNUICallback('highlightNearbyPlayer', function(data, cb)
    setHighlightedTradeTarget(data and data.targetId or nil)
    cb({ ok = true })
end)

RegisterNUICallback('giveItemToPlayer', function(data, cb)
    setHighlightedTradeTarget(nil)
    local res = lib.callback.await('arcane_inventory:giveItemToPlayer', false, data)
    if res and res.player and InvClient.ApplyServerPlayerSync then
        InvClient.ApplyServerPlayerSync(res.player)
    end
    cb(res or { ok = false })
end)

RegisterNUICallback('requestTrade', function(data, cb)
    setHighlightedTradeTarget(nil)
    local res = lib.callback.await('arcane_inventory:requestTrade', false, data and data.targetId)
    cb(res or { ok = false })
end)

RegisterNUICallback('updateTradeOffer', function(data, cb)
    local res = lib.callback.await('arcane_inventory:updateTradeOffer', false, data)
    cb(res or { ok = false })
end)

RegisterNUICallback('setTradeReady', function(data, cb)
    local res = lib.callback.await('arcane_inventory:setTradeReady', false, data and data.ready == true)
    cb(res or { ok = false })
end)

RegisterNUICallback('cancelTrade', function(_, cb)
    setHighlightedTradeTarget(nil)
    local res = lib.callback.await('arcane_inventory:cancelTrade', false)
    cb(res or { ok = true })
end)
