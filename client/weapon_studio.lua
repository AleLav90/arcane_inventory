InvClient.Studio = {}

local studioActive = false
local studioCam = nil
local studioObj = nil
local studioIsWeaponObj = false
local studioItemName = nil
local studioOrigin = vec3(0.0, 0.0, 750.0)
local studioCenterOffset = vec3(0.0, 0.0, 0.0)
local studioYaw = 0.0
local studioPitch = 6.0
local studioBaseDist = 0.95
local studioZoomFactor = 1.0

local MeleeOrPropOnlyWeapons = {
    ['WEAPON_KNIFE']      = true,
    ['WEAPON_BAT']        = true,
    ['WEAPON_FLASHLIGHT'] = true,
    ['WEAPON_CROWBAR']    = true,
    ['WEAPON_MACHETE']    = true,
    ['WEAPON_HATCHET']    = true,
}

local function requestWeaponAssetBlocking(wHash, timeoutMs)
    if HasWeaponAssetLoaded(wHash) then return true end
    RequestWeaponAsset(wHash, 31, 0)
    local deadline = GetGameTimer() + (timeoutMs or 1500)
    while not HasWeaponAssetLoaded(wHash) and GetGameTimer() < deadline do
        Wait(15)
    end
    return HasWeaponAssetLoaded(wHash)
end

local function applyComponentsToStudioWeapon(weaponObj, weaponName, attachmentsMap)
    if not weaponObj or not DoesEntityExist(weaponObj) or not weaponName then return end
    local sup = GetWeaponSupportedAttachments and GetWeaponSupportedAttachments(weaponName) or nil
    if not sup then return end

    local att = type(attachmentsMap) == 'table' and attachmentsMap or {}
    for slotId, compName in pairs(sup) do
        local compHash = joaat(compName)
        if att[slotId] then
            local compModel = GetWeaponComponentTypeModel(compHash)
            if compModel and compModel ~= 0 and IsModelInCdimage(compModel) then
                lib.requestModel(compModel, 1200)
            end
            if not HasWeaponGotWeaponComponent(weaponObj, compHash) then
                GiveWeaponComponentToWeaponObject(weaponObj, compHash)
            end
            if compModel and compModel ~= 0 then
                SetModelAsNoLongerNeeded(compModel)
            end
        else
            if HasWeaponGotWeaponComponent(weaponObj, compHash) then
                RemoveWeaponComponentFromWeaponObject(weaponObj, compHash)
            end
        end
    end
end

local function updateStudioEntityTransform()
    if not studioObj or not DoesEntityExist(studioObj) then return end
    SetEntityRotation(studioObj, studioPitch, 0.0, studioYaw, 2, true)
    local worldCenter = GetOffsetFromEntityInWorldCoords(studioObj, studioCenterOffset.x, studioCenterOffset.y, studioCenterOffset.z)
    local curPos = GetEntityCoords(studioObj)
    local delta = studioOrigin - worldCenter
    if #(delta) > 0.0005 then
        SetEntityCoordsNoOffset(studioObj, curPos.x + delta.x, curPos.y + delta.y, curPos.z + delta.z, false, false, false)
    end
end

local function updateStudioCameraPosition()
    if not studioCam or not DoesCamExist(studioCam) then return end
    local dist = math.max(0.32, math.min(2.8, studioBaseDist * studioZoomFactor))
    SetCamCoord(studioCam, studioOrigin.x, studioOrigin.y - dist, studioOrigin.z + 0.02)
    PointCamAtCoord(studioCam, studioOrigin.x, studioOrigin.y, studioOrigin.z)
end

local function drawStudioBackdropAndLights()
    local backY = studioOrigin.y + 1.65
    local halfW = 4.6
    local halfH = 3.0
    local x1, x2 = studioOrigin.x - halfW, studioOrigin.x + halfW
    local z1, z2 = studioOrigin.z - halfH, studioOrigin.z + halfH

    DrawPoly(x1, backY, z2, x2, backY, z2, x2, backY, z1, 10, 14, 23, 246)
    DrawPoly(x1, backY, z2, x2, backY, z1, x1, backY, z1, 10, 14, 23, 246)
    DrawPoly(x2, backY, z1, x2, backY, z2, x1, backY, z2, 10, 14, 23, 246)
    DrawPoly(x1, backY, z1, x2, backY, z1, x1, backY, z2, 10, 14, 23, 246)

    DrawLightWithRange(studioOrigin.x + 0.55, studioOrigin.y - 1.15, studioOrigin.z + 0.65, 255, 248, 238, 4.5, 4.2)
    DrawLightWithRange(studioOrigin.x - 0.85, studioOrigin.y - 0.90, studioOrigin.z - 0.25, 145, 195, 255, 4.0, 2.4)
    DrawLightWithRange(studioOrigin.x - 0.35, studioOrigin.y + 0.55, studioOrigin.z + 0.55, 245, 168, 38, 3.5, 2.6)
end

function InvClient.Studio.Close()
    if not studioActive and not studioObj and not studioCam then return end
    studioActive = false
    studioIsWeaponObj = false
    studioItemName = nil

    if studioObj and DoesEntityExist(studioObj) then
        DeleteObject(studioObj)
    end
    studioObj = nil

    if studioCam and DoesCamExist(studioCam) then
        RenderScriptCams(false, false, 0, true, false)
        DestroyCam(studioCam, false)
    end
    studioCam = nil

    ClearFocus()
    ClearHdArea()
end

function InvClient.Studio.Open(itemData)
    if type(itemData) ~= 'table' or not itemData.name then return false end
    InvClient.Studio.Close()

    local itemName = itemData.name
    local upperName = string.upper(itemName)
    local def = GetItemDefinition(itemName)
    local ped = PlayerPedId()
    local pCoords = GetEntityCoords(ped)

    studioOrigin = vec3(pCoords.x, pCoords.y, math.max(pCoords.z + 460.0, 720.0))
    SetFocusPosAndVel(studioOrigin.x, studioOrigin.y, studioOrigin.z, 0.0, 0.0, 0.0)
    SetHdArea(studioOrigin.x, studioOrigin.y, studioOrigin.z, 25.0)

    local isFirearm = (def and def.weapon == true) and not MeleeOrPropOnlyWeapons[upperName]
    local createdObj = nil
    studioIsWeaponObj = false

    if isFirearm then
        local wHash = joaat(upperName)
        if requestWeaponAssetBlocking(wHash, 1600) then
            local attachments = (itemData.metadata and itemData.metadata.attachments) or {}
            local sup = GetWeaponSupportedAttachments and GetWeaponSupportedAttachments(upperName) or nil
            if sup then
                for slotId, compName in pairs(sup) do
                    if attachments[slotId] then
                        local compModel = GetWeaponComponentTypeModel(joaat(compName))
                        if compModel and compModel ~= 0 and IsModelInCdimage(compModel) then
                            lib.requestModel(compModel, 1000)
                        end
                    end
                end
            end

            createdObj = CreateWeaponObject(wHash, 1, studioOrigin.x, studioOrigin.y, studioOrigin.z, true, 1.0, 0)
            if createdObj and createdObj > 0 and DoesEntityExist(createdObj) then
                studioIsWeaponObj = true
                applyComponentsToStudioWeapon(createdObj, upperName, attachments)
            end
        end
    end

    if not createdObj or createdObj <= 0 or not DoesEntityExist(createdObj) then
        local propName = (def and def.visualModel)
            or (WeaponCustomConfig and WeaponCustomConfig.InspectPropModels and (WeaponCustomConfig.InspectPropModels[itemName] or WeaponCustomConfig.InspectPropModels[upperName]))
            or 'prop_med_bag_01b'
        local mHash = joaat(propName)
        if not IsModelInCdimage(mHash) then
            mHash = `prop_med_bag_01b`
        end
        lib.requestModel(mHash, 2000)
        createdObj = CreateObject(mHash, studioOrigin.x, studioOrigin.y, studioOrigin.z, false, false, false)
        SetModelAsNoLongerNeeded(mHash)
    end

    if not createdObj or createdObj <= 0 or not DoesEntityExist(createdObj) then
        ClearFocus()
        ClearHdArea()
        return false
    end

    FreezeEntityPosition(createdObj, true)
    SetEntityCollision(createdObj, false, false)
    SetEntityCompletelyDisableCollision(createdObj, false, true)

    local objModel = GetEntityModel(createdObj)
    local minDim, maxDim = GetModelDimensions(objModel)
    studioCenterOffset = (minDim + maxDim) * 0.5
    local span = #(maxDim - minDim)
    if span < 0.08 or span > 8.0 then span = 0.65 end

    studioObj = createdObj
    studioItemName = isFirearm and upperName or itemName
    studioYaw = isFirearm and 90.0 or 25.0
    studioPitch = 4.0
    studioZoomFactor = 1.0
    studioBaseDist = isFirearm
        and math.max(0.58, math.min(1.45, span * 1.08))
        or math.max(0.55, math.min(2.25, span * 1.25))

    updateStudioEntityTransform()

    studioCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamFov(studioCam, 38.0)
    updateStudioCameraPosition()
    SetCamActive(studioCam, true)
    RenderScriptCams(true, false, 0, true, false)

    studioActive = true
    CreateThread(function()
        while studioActive do
            drawStudioBackdropAndLights()
            Wait(0)
        end
    end)

    return true
end

function InvClient.Studio.UpdateAttachments(attachmentsMap)
    if not studioActive or not studioIsWeaponObj or not studioObj or not DoesEntityExist(studioObj) then
        return false
    end
    applyComponentsToStudioWeapon(studioObj, studioItemName, attachmentsMap)
    updateStudioEntityTransform()
    PlaySoundFrontend(-1, 'WEAPON_ATTACHMENT_EQUIP', 'HUD_AMMO_SHOP_SOUNDSET', true)
    return true
end

function InvClient.Studio.Rotate(deltaX, deltaY)
    if not studioActive or not studioObj or not DoesEntityExist(studioObj) then return end
    studioYaw = (studioYaw - (tonumber(deltaX) or 0.0) * 0.45) % 360.0
    studioPitch = math.max(-68.0, math.min(68.0, studioPitch + (tonumber(deltaY) or 0.0) * 0.35))
    updateStudioEntityTransform()
end

function InvClient.Studio.Zoom(delta)
    if not studioActive then return end
    local step = (tonumber(delta) or 0.0) > 0 and 0.10 or -0.10
    studioZoomFactor = math.max(0.48, math.min(1.85, studioZoomFactor + step))
    updateStudioCameraPosition()
end

function InvClient.Studio.ResetView()
    if not studioActive then return end
    studioYaw = studioIsWeaponObj and 90.0 or 25.0
    studioPitch = 4.0
    studioZoomFactor = 1.0
    updateStudioEntityTransform()
    updateStudioCameraPosition()
end

AddEventHandler('onResourceStop', function(resName)
    if resName ~= GetCurrentResourceName() then return end
    InvClient.Studio.Close()
end)
