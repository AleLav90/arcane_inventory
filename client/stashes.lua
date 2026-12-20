local spawnedStashProps = {}
local stashTextShown = nil

local function drawStashBadge3D(coords, text)
    local onScreen, sx, sy = World3dToScreen2d(coords.x, coords.y, coords.z)
    if not onScreen then return end
    SetTextScale(0.32, 0.32)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(56, 189, 248, 240)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(InvLocale.prompt(text))
    EndTextCommandDisplayText(sx, sy)
end

CreateThread(function()
    local filter = InvClient.NewProximityFilter(45.0, spawnedStashProps)
    local empty = {}
    while true do
        local sleep = 1000
        if InvClient.PlayerLoaded and not LocalPlayer.state['arcane:inCharCreator'] then
            local ped = PlayerPedId()
            local pCoords = GetEntityCoords(ped)
            local nearestIdx = nil
            local nearestCfg = nil
            local nearestDist = 2.4

            for _, item in ipairs(filter(InvConfig.WorldStashes or empty, pCoords)) do
                local idx, cfg, sPos = item.id, item.data, item.pos
                local dist = #(pCoords - sPos)

                if dist < 45.0 then
                    if cfg.prop and (not spawnedStashProps[idx] or not DoesEntityExist(spawnedStashProps[idx])) then
                        if IsModelInCdimage(cfg.prop) then
                            lib.requestModel(cfg.prop, 3000)
                            local obj = CreateObject(cfg.prop, sPos.x, sPos.y, sPos.z - 1.0, false, false, false)
                            SetEntityHeading(obj, cfg.coords.w or 0.0)
                            PlaceObjectOnGroundProperly(obj)
                            FreezeEntityPosition(obj, true)
                            spawnedStashProps[idx] = obj
                            SetModelAsNoLongerNeeded(cfg.prop)
                        end
                    end

                    if dist <= 10.0 then
                        sleep = 0
                        DrawMarker(
                            25,
                            sPos.x, sPos.y, sPos.z - 0.96,
                            0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                            0.95, 0.95, 0.95,
                            56, 189, 248, 130,
                            false, false, 2, false, nil, nil, false
                        )
                        if dist <= 6.5 and not InvClient.IsOpen() then
                            drawStashBadge3D(vec3(sPos.x, sPos.y, sPos.z + 1.05), ('🗄️ %s'):format(cfg.label))
                        end
                    end

                    if dist <= nearestDist and not IsPedInAnyVehicle(ped, false) then
                        nearestDist = dist
                        nearestIdx = idx
                        nearestCfg = cfg
                    end
                elseif spawnedStashProps[idx] then
                    if DoesEntityExist(spawnedStashProps[idx]) then
                        DeleteObject(spawnedStashProps[idx])
                    end
                    spawnedStashProps[idx] = nil
                end
            end

            if nearestIdx and nearestCfg and not InvClient.IsBusy() then
                local prompt = ('[TAB] Apri %s'):format(nearestCfg.label)
                if stashTextShown ~= prompt then
                    stashTextShown = prompt
                    lib.showTextUI(InvLocale.text(prompt), { position = 'right-center' })
                end
            elseif stashTextShown then
                lib.hideTextUI()
                stashTextShown = nil
            end
        end

        Wait(sleep)
    end
end)

function InvClient.GetNearestWorldStashCandidate()
    if not InvClient.PlayerLoaded or LocalPlayer.state['arcane:inCharCreator'] then return nil end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return nil end
    local pCoords = GetEntityCoords(ped)
    local bestIdx, bestDist, bestCoords = nil, 2.4, nil

    for idx, cfg in ipairs(InvConfig.WorldStashes or {}) do
        local sPos = vec3(cfg.coords.x, cfg.coords.y, cfg.coords.z)
        local dist = #(pCoords - sPos)
        if dist <= bestDist then
            bestDist = dist
            bestIdx = idx
            bestCoords = sPos
        end
    end

    if bestIdx then
        return { dist = bestDist, index = bestIdx, coords = bestCoords }
    end
    return nil
end

function InvClient.OpenWorldStashByIndex(worldStashIdx)
    if InvClient.IsOpen() then return false end
    local res = lib.callback.await('arcane_inventory:prepareWorldStash', false, worldStashIdx)
    if res and res.ok and res.stashId then
        return InvClient.OpenInventory(res.stashId, nil, { allowWhileBusy = true })
    elseif res and res.reason then
        InvLocale.notify({ title = 'Deposito', description = res.reason, type = 'error' })
    end
    return false
end

AddEventHandler('onResourceStop', function(resName)
    if resName ~= GetCurrentResourceName() then return end
    for _, obj in pairs(spawnedStashProps) do
        if DoesEntityExist(obj) then
            DeleteObject(obj)
        end
    end
end)
