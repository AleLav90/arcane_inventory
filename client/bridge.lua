InvClientBridge = {}

local activeTrunkVehicle = nil

local function isArcaneCoreRunning()
    return GetResourceState('arcane_core') == 'started'
end

CreateThread(function()
    while not NetworkIsSessionActive() do
        Wait(250)
    end
    Wait(400)
    if not isArcaneCoreRunning() then
        TriggerServerEvent('arcane_inventory:server:playerJoined')
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    if not isArcaneCoreRunning() then
        TriggerServerEvent('arcane_inventory:server:playerJoined')
    end
end)

RegisterNetEvent('esx:playerLoaded', function()
    if not isArcaneCoreRunning() then
        TriggerServerEvent('arcane_inventory:server:playerJoined')
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    if InvClient and InvClient.CloseInventory then
        InvClient.CloseInventory()
    end
end)

RegisterNetEvent('esx:onPlayerLogout', function()
    if InvClient and InvClient.CloseInventory then
        InvClient.CloseInventory()
    end
end)

CreateThread(function()
    Wait(150)
    if isArcaneCoreRunning() then return end

    lib.callback.register('arcane:client:playConsumeAnim', function(category, label)
        local animDict = 'mp_player_inteat@burger'
        local animClip = 'mp_player_int_eat_burger'
        local duration = 2800
        local actionLabel = ('Consumando %s...'):format(label or 'oggetto')

        if category == 'drink' then
            animDict = 'mp_player_intdrink'
            animClip = 'loop_bottle'
            duration = 2500
            actionLabel = ('Bevendo %s...'):format(label or 'bevanda')
        elseif category == 'medical' then
            animDict = 'amb@medic@standing@tendtodead@idle_a'
            animClip = 'idle_a'
            duration = 3600
            actionLabel = ('Applicando %s...'):format(label or 'cura')
        end

        local ok = lib.progressBar({
            duration = duration,
            label = InvLocale.text(actionLabel),
            useWhileDead = false,
            canCancel = true,
            disable = {
                move = false,
                car = false,
                combat = true
            },
            anim = {
                dict = animDict,
                clip = animClip
            }
        })
        return ok == true
    end)

    lib.callback.register('arcane:client:tryUseReviveItem', function()
        local ped = PlayerPedId()
        local pCoords = GetEntityCoords(ped)
        local closestPlayer, closestDist = nil, 2.8

        for _, ply in ipairs(GetActivePlayers()) do
            if ply ~= PlayerId() then
                local tPed = GetPlayerPed(ply)
                if tPed and tPed > 0 and DoesEntityExist(tPed) then
                    local dist = #(pCoords - GetEntityCoords(tPed))
                    if dist <= closestDist and (IsPedDeadOrDying(tPed, true) or GetEntityHealth(tPed) <= 105) then
                        closestDist = dist
                        closestPlayer = GetPlayerServerId(ply)
                    end
                end
            end
        end

        if not closestPlayer then
            InvLocale.notify({ title = 'Inventario', description = 'Nessun giocatore ferito nelle vicinanze!', type = 'error' })
            return 0
        end

        local ok = lib.progressBar({
            duration = 5000,
            label = InvLocale.text('Rianimando giocatore...'),
            useWhileDead = false,
            canCancel = true,
            disable = { move = true, car = true, combat = true },
            anim = { dict = 'mini@cpr@char_a@cpr_str', clip = 'cpr_pumpchest' }
        })
        return ok and closestPlayer or 0
    end)

    RegisterNetEvent('arcane:client:applyDirectEffects', function(healAmount, staminaBoost)
        local ped = PlayerPedId()
        if not ped or ped <= 0 or not DoesEntityExist(ped) then return end

        local heal = tonumber(healAmount) or 0
        if heal > 0 and not IsEntityDead(ped) then
            local maxHp = GetEntityMaxHealth(ped)
            local curHp = GetEntityHealth(ped)
            SetEntityHealth(ped, math.min(maxHp, curHp + heal))
        end

        local stam = tonumber(staminaBoost) or 0
        if stam > 0 then
            RestorePlayerStamina(PlayerId(), math.min(1.0, stam / 100.0))
        end
    end)

    RegisterNetEvent('arcane_inventory:client:standaloneRevive', function()
        local ped = PlayerPedId()
        local c = GetEntityCoords(ped)
        local h = GetEntityHeading(ped)
        NetworkResurrectLocalPlayer(c.x, c.y, c.z, h, true, false)
        ped = PlayerPedId()
        ClearPedBloodDamage(ped)
        SetEntityHealth(ped, GetEntityMaxHealth(ped))
    end)
end)

function InvClientBridge.GetNearestVehicleTrunkCandidate(pCoords)
    if not (InvConfig.Standalone and InvConfig.Standalone.EnableBuiltinVehicleTrunk ~= false) then return nil end

    local vehicles = GetGamePool('CVehicle')
    local bestVeh, bestDist, bestTrunkPos = nil, 2.5, nil

    for i = 1, #vehicles do
        local veh = vehicles[i]
        if veh and veh > 0 and DoesEntityExist(veh) and GetEntityHealth(veh) > 0 then
            local vClass = GetVehicleClass(veh)
            if vClass ~= 8 and vClass ~= 13 and vClass ~= 14 and vClass ~= 15 and vClass ~= 16 and vClass ~= 21 then
                local bootBone = GetEntityBoneIndexByName(veh, 'boot')
                local trunkPos
                if bootBone and bootBone ~= -1 then
                    trunkPos = GetWorldPositionOfEntityBone(veh, bootBone)
                else
                    local minDim, _ = GetModelDimensions(GetEntityModel(veh))
                    trunkPos = GetOffsetFromEntityInWorldCoords(veh, 0.0, minDim.y - 0.35, 0.2)
                end

                local dist = #(pCoords - trunkPos)
                if dist < bestDist then
                    bestDist = dist
                    bestVeh = veh
                    bestTrunkPos = trunkPos
                end
            end
        end
    end

    if bestVeh then
        return {
            veh = bestVeh,
            dist = bestDist,
            coords = bestTrunkPos
        }
    end
    return nil
end

function InvClientBridge.OpenVehicleTrunk(veh)
    if not veh or not DoesEntityExist(veh) then return false end
    -- Only the server can check keys, keyrings and registered vehicle guards.
    local plate = GetVehicleNumberPlateText(veh) or ''
    local opened = InvClient.OpenInventory(nil, {
        kind = 'trunk',
        plate = plate,
        vehClass = GetVehicleClass(veh)
    }, { allowWhileBusy = true })

    if opened and DoesEntityExist(veh) and GetVehicleDoorAngleRatio(veh, 5) < 0.01 then
        activeTrunkVehicle = veh
        SetVehicleDoorOpen(veh, 5, false, false)
    end
    return opened
end

local function closeInventoryTrunk()
    if activeTrunkVehicle and DoesEntityExist(activeTrunkVehicle) then
        SetVehicleDoorShut(activeTrunkVehicle, 5, false)
    end
    activeTrunkVehicle = nil
end
AddEventHandler('arcane:client:inventoryClosed', closeInventoryTrunk)
AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then closeInventoryTrunk() end
end)

CreateThread(function()
    Wait(1000)
    if GetResourceState('arcane_medical') == 'started' then return end

    local wasDead = false
    local lastDeathCoords = nil

    while true do
        local ds = InvConfig and InvConfig.DeathAndSearch
        if not ds or ds.AutoDropOnRespawn == false or tostring(ds.DeathLootMode or 'tarkov'):lower() == 'keep_all' then
            Wait(2500)
        else
            local ped = PlayerPedId()
            if ped and ped > 0 and DoesEntityExist(ped) then
                local deadNow = IsEntityDead(ped) or IsPedDeadOrDying(ped, true)
                if deadNow and not wasDead then
                    wasDead = true
                    lastDeathCoords = GetEntityCoords(ped)
                    if InvClient and InvClient.CloseInventory then
                        InvClient.CloseInventory()
                    end
                elseif not deadNow and wasDead then
                    wasDead = false
                    local respawnCoords = GetEntityCoords(ped)
                    if lastDeathCoords and #(respawnCoords - lastDeathCoords) > 15.0 then
                        TriggerServerEvent('arcane_inventory:server:onStandaloneRespawnDrop', {
                            x = lastDeathCoords.x,
                            y = lastDeathCoords.y,
                            z = lastDeathCoords.z
                        })
                    end
                    lastDeathCoords = nil
                end
            end
            Wait(600)
        end
    end
end)
