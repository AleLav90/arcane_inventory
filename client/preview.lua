-- The camera renders behind the entire NUI. Only the equipment stage is transparent.
local E = InvClient.Equipment
local session, viewport, scene
local studio, dirty, failed = false, false, false
local yaw, zoom = 0.0, 1.0

local lastStatus
local function status(active, reason)
    local key = reason or tostring(active)
    if key == lastStatus then return end
    lastStatus = key
    SendNUIMessage({ action = 'previewStatus', active = active, reason = reason })
end

local function release()
    local s = scene
    if not s then return end
    scene = nil
    for _, obj in pairs(s.props) do
        if DoesEntityExist(obj) then DeleteObject(obj) end
    end
    if s.ped and s.ped ~= PlayerPedId() and DoesEntityExist(s.ped) then DeletePed(s.ped) end
    status(false)
end

local function blocked(ped)
    local state = LocalPlayer.state
    return not InvClient.IsOpen() or not DoesEntityExist(ped) or IsEntityDead(ped)
        or IsPauseMenuActive() or state['arcane:inPauseMenu']
        or state['arcane:inCharCreator'] or state['arcane:isDead']
        or IsPedInAnyVehicle(ped, false) or IsCutsceneActive()
end

-- Project the center of the equipment panel into the current camera's view.
-- Rotate the entire local frame with the camera so the model stays upright
-- on screen even when the player looks up or down.
local function applyPose(s, cam)
    local p = cam + s.offset
    SetEntityCoordsNoOffset(s.ped, p.x, p.y, p.z, true, true, false)
    SetEntityQuaternion(s.ped, s.qx, s.qy, s.qz, s.qw)
    return p, cam
end

local function placeIntegrated(s)
    local cam = GetFinalRenderedCamCoord()
    local rot = GetFinalRenderedCamRot(2)
    local fov, aspect = GetFinalRenderedCamFov(), GetAspectRatio(false)
    -- Translation alone only moves the origin. Keep applying the frozen clone's pose.
    if s.rot == rot and s.fov == fov and s.aspect == aspect and s.view == viewport
        and s.yaw == yaw and s.zoom == zoom then
        return applyPose(s, cam)
    end
    local pitch, roll, heading = math.rad(rot.x), math.rad(rot.y), math.rad(rot.z)
    local cp, sp = math.cos(pitch), math.sin(pitch)
    local ch, sh = math.cos(heading), math.sin(heading)
    local cr, sr = math.cos(roll), math.sin(roll)
    local span = 2.34 / (viewport.h * zoom)
    local depth = span / (2 * math.tan(math.rad(math.max(5.0, fov) * 0.5)))
    local x = (viewport.x - 0.5) * span * aspect
    local z = (0.5 - viewport.y + 0.035 * viewport.h) * span
    local right, up = cr*x + sr*z, cr*z - sr*x
    local forward = cp*depth - sp*up
    s.offset = vec3(ch*right - sh*forward, sh*right + ch*forward, sp*depth + cp*up)

    -- Camera orientation (ZXY) followed by the user's local turn around Z.
    local a, b = math.cos(heading/2), math.sin(heading/2)
    local c, d = math.cos(pitch/2), math.sin(pitch/2)
    local e, f = math.cos(roll/2), math.sin(roll/2)
    local qx, qy = a*d*e - b*c*f, a*c*f + b*d*e
    local qz, qw = b*c*e + a*d*f, a*c*e - b*d*f
    local turn = (math.rad(180.0 + yaw) - math.atan(x, depth)) / 2
    local u, v = math.cos(turn), math.sin(turn)
    s.rot, s.fov, s.aspect, s.view, s.yaw, s.zoom = rot, fov, aspect, viewport, yaw, zoom
    s.qx, s.qy, s.qz, s.qw = qx*u + qy*v, qy*u - qx*v, qz*u + qw*v, qw*u - qz*v
    return applyPose(s, cam)
end

local function syncProps(s)
    local gear = LocalPlayer.state['arcane:visualGear'] or {}
    local signature = json.encode(gear)
    if s.loading or signature == s.gear then return end
    for key, obj in pairs(s.props) do
        if DoesEntityExist(obj) then DeleteObject(obj) end
        s.props[key] = nil
    end
    s.loading, s.gear = true, signature
    CreateThread(function()
        if scene ~= s then return end
        local ok, err = pcall(E.SyncPreviewProps, s.ped, gear, s.props, function() return scene == s end)
        s.loading = false
        if not ok then print('[arcane_inventory] Preview props: ' .. tostring(err)) end
    end)
end

local function createScene()
    local s = { props = {}, source = PlayerPedId() }
    scene = s
    s.ped = ClonePed(s.source, false, false, false)
    assert(s.ped ~= 0 and s.ped ~= s.source and DoesEntityExist(s.ped), 'ClonePed')
    SetEntityAsMissionEntity(s.ped, true, true)
    SetEntityCollision(s.ped, false, false)
    FreezeEntityPosition(s.ped, true)
    SetEntityInvincible(s.ped, true)
    SetBlockingOfNonTemporaryEvents(s.ped, true)
    SetPedCanRagdoll(s.ped, false)
    ClearPedTasksImmediately(s.ped)
    RemoveAllPedWeapons(s.ped, true)
    SetEntityVisible(s.ped, true, false)
    ResetEntityAlpha(s.ped)
    TaskStandStill(s.ped, -1)
    SetEntityNoCollisionEntity(s.ped, s.source, false)
    dirty = false
end

local function update()
    if not viewport or studio or failed then return 150 end
    local ped = PlayerPedId()
    if blocked(ped) then
        if scene then release() end
        status(false, 'Anteprima sospesa')
        return 600
    end
    -- Keep GTA's idle cinematic from taking over the integrated preview.
    -- Reset before testing camera availability, including when opening from idle.
    local now = GetGameTimer()
    if not scene or not scene.idleResetAt or now - scene.idleResetAt >= 1000 then
        InvalidateIdleCam()
        if scene then scene.idleResetAt = now end
    end
    if scene and (not DoesEntityExist(scene.ped) or scene.source ~= ped
        or GetEntityModel(scene.ped) ~= GetEntityModel(ped)) then release() end
    if not IsGameplayCamRendering() then
        release()
        status(false, 'Camera occupata')
        return 500
    end
    if not scene then createScene() end
    local s = scene
    if dirty then
        dirty = false
        ClonePedToTarget(s.source, s.ped)
        RemoveAllPedWeapons(s.ped, true)
    end
    local p, cam = placeIntegrated(s)
    status(true)
    if not s.nextSync or now >= s.nextSync then
        s.nextSync = now + 400
        syncProps(s)
    end
    -- Only suppress the native overlay while the panel overlaps the radar.
    if viewport.x < 0.32 and viewport.y + viewport.h * 0.5 > 0.72 then
        HideHudAndRadarThisFrame()
    end
    -- Short-range fill from the viewer, independent of the clone's rotation.
    local dx, dy, dz = cam.x - p.x, cam.y - p.y, cam.z - p.z
    local k = 0.95 / math.max(0.1, math.sqrt(dx*dx + dy*dy + dz*dz))
    DrawLightWithRange(p.x + dx*k, p.y + dy*k, p.z + dz*k + 0.32,
        255, 242, 225, 2.05, 2.0)
    return 0
end

function E.StartPreviewCamera()
    E.StopPreviewCamera()
    local token = {}
    session = token
    CreateThread(function()
        while session == token do
            local ok, delay = pcall(update)
            if not ok then
                print('[arcane_inventory] Preview: ' .. tostring(delay))
                failed = true
                release()
                status(false, '3D non disponibile')
                delay = 300
            end
            Wait(delay)
        end
    end)
end

function E.StopPreviewCamera()
    lastStatus = nil
    session, viewport, studio, failed = nil, nil, false, false
    yaw, zoom = 0.0, 1.0
    release()
end

function E.SetPreviewStudio(active)
    studio = active
    if active then release() end
end

function E.SetPreviewViewport(cx, cy, hr, enabled)
    if not session then return end
    if enabled and failed then failed = false end
    if not enabled then
        failed = false
        lastStatus = nil
        viewport = nil
        release()
        return
    end
    if not (tonumber(cx) and tonumber(cy) and tonumber(hr)) then return end
    cx, cy, hr = tonumber(cx), tonumber(cy), tonumber(hr)
    viewport = { x = math.max(0, math.min(1,cx)), y = math.max(0,math.min(1,cy)), h = math.max(0.15,math.min(1,hr)) }
    if scene then placeIntegrated(scene) end
end

function E.RefreshPreviewPed()
    dirty = true
end

function E.RotatePreviewCamera(dx)
    if not scene then return end
    yaw = (yaw - (tonumber(dx) or 0) * 0.5) % 360.0
end

RegisterNUICallback('zoomPreview', function(data, cb)
    if scene then
        if data.reset then yaw, zoom = 0.0, 1.0
        else zoom = math.max(0.75, math.min(1.10, zoom + (tonumber(data.step) or 0) * 0.1)) end
        placeIntegrated(scene)
    end
    cb({ok=true})
end)
