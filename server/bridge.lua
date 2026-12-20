InvBridge = {}
InvBridge.Framework = 'standalone'
InvBridge.OnPlayerLoadedCallback = nil
InvBridge.OnPlayerUnloadedCallback = nil

local ActiveProfiles = {}
local cachedESX = nil
local cachedQBCore = nil

local BuiltinSkillsDef = {
    strength = {
        id = 'strength',
        label = 'Forza Fisica',
        icon = '💪',
        maxLevel = 10,
        description = 'Aumenta il carico massimo trasportabile nello zaino (+3.0 kg per livello).'
    },
    medicine = {
        id = 'medicine',
        label = 'Medicina da Campo',
        icon = '🩺',
        maxLevel = 10,
        description = 'Migliora del +10% per livello l\'efficacia di bende, kit medici e farmaci.'
    },
    survival = {
        id = 'survival',
        label = 'Istinto di Sopravvivenza',
        icon = '🔥',
        maxLevel = 10,
        description = 'Riduce il consumo energetico e migliora la resa nello smontaggio materiali.'
    },
    athletics = {
        id = 'athletics',
        label = 'Atletica & Resistenza',
        icon = '⚡',
        maxLevel = 10,
        description = 'Aumenta il recupero di fiato e resistenza negli spostamenti rapidi.'
    }
}

local function isResAvailable(resName)
    local st = GetResourceState(resName)
    return st == 'started' or st == 'starting'
end

local function detectFramework()
    local cfg = tostring(InvConfig.Framework or 'auto'):lower()
    if cfg ~= 'auto' and cfg ~= '' then
        return cfg
    end
    if isResAvailable('arcane_core') then return 'arcane' end
    if isResAvailable('qbx_core') then return 'qbox' end
    if isResAvailable('qb-core') then return 'qb' end
    if isResAvailable('es_extended') then return 'esx' end
    return 'standalone'
end

InvBridge.Framework = detectFramework()
print(('^2[%s]^7 Modalità Framework attiva: ^3%s^7'):format(GetCurrentResourceName(), InvBridge.Framework:upper()))

local function getESX()
    if cachedESX then return cachedESX end
    if GetResourceState('es_extended') == 'started' then
        local ok, obj = pcall(function()
            return exports['es_extended']:getSharedObject()
        end)
        if ok and obj then cachedESX = obj end
    end
    return cachedESX
end

local function getQBCore()
    if cachedQBCore then return cachedQBCore end
    if GetResourceState('qb-core') == 'started' then
        local ok, obj = pcall(function()
            return exports['qb-core']:GetCoreObject()
        end)
        if ok and obj then cachedQBCore = obj end
    end
    return cachedQBCore
end

local function extractStandaloneIdentifier(src)
    local prefOrder = { 'license2:', 'license:', 'fivem:', 'steam:', 'discord:' }
    local idents = GetPlayerIdentifiers(src) or {}
    for _, pref in ipairs(prefOrder) do
        for _, id in ipairs(idents) do
            if id:sub(1, #pref) == pref then
                return id
            end
        end
    end
    return idents[1] or ('player_' .. tostring(src))
end

local function makeShortStateId(identifier)
    local clean = tostring(identifier or ''):gsub('^[^:]+:', ''):gsub('[^%w]', ''):upper()
    if #clean > 10 then
        clean = clean:sub(-10)
    end
    return clean ~= '' and clean or 'SURV01'
end

local function isSkillsEnabled()
    if InvBridge.Framework == 'arcane' then return true end
    local opt = InvConfig.Standalone and InvConfig.Standalone.EnableBuiltinSkills
    return opt == true
end

local function isScrapShown()
    if InvBridge.Framework == 'arcane' then return true end
    local opt = InvConfig.Standalone and InvConfig.Standalone.ShowScrapCurrency
    return opt == true
end

function InvBridge:GetUIFeatures()
    return {
        framework = InvBridge.Framework,
        brandTitle = (InvConfig.Standalone and InvConfig.Standalone.BrandTitle) or 'ARCANE // SURVIVAL GEAR',
        showScrap = isScrapShown(),
        showSkills = isSkillsEnabled()
    }
end

local function xpRequiredForLevel(lvl)
    local l = math.max(1, tonumber(lvl) or 1)
    return math.floor(250 * (l ^ 1.32))
end

local function defaultProgression()
    return {
        level = 1,
        xp = 0,
        points = 0,
        skills = {},
        accounts = {
            cash = tonumber(InvConfig.Standalone and InvConfig.Standalone.DefaultCash) or 0,
            dirty_money = 0,
            scrap = 0
        }
    }
end

local function buildStarterLoadout()
    local inv = {}
    local slotIdx = 1
    for _, entry in ipairs(InvConfig.StarterItems or {}) do
        local def = GetItemDefinition and GetItemDefinition(entry.name) or nil
        if def and slotIdx <= (InvConfig.BaseMaxSlots or 35) then
            local meta = { durability = 100 }
            if def.weapon then
                meta.serial = ('ARC-%06d'):format(math.random(100000, 999999))
            end
            inv[tostring(slotIdx)] = {
                name = def.name,
                count = math.max(1, tonumber(entry.count) or 1),
                slot = slotIdx,
                metadata = meta
            }
            slotIdx = slotIdx + 1
        end
    end

    local eq = {}
    for eqSlot, itemName in pairs(InvConfig.StarterEquipment or {}) do
        local def = GetItemDefinition and GetItemDefinition(itemName) or nil
        if def and def.equipSlot == eqSlot then
            eq[eqSlot] = {
                name = def.name,
                count = 1,
                slot = eqSlot,
                metadata = { durability = 100 }
            }
        end
    end
    return inv, eq
end

local function queryLiveIdentity(src)
    src = tonumber(src)
    if not src or src <= 0 or not GetPlayerName(src) then return nil end

    if InvBridge.Framework == 'qbox' and GetResourceState('qbx_core') == 'started' then
        local ok, p = pcall(function() return exports.qbx_core:GetPlayer(src) end)
        if ok and p and p.PlayerData and p.PlayerData.citizenid then
            local pd = p.PlayerData
            local ci = pd.charinfo or {}
            local fullName = ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):gsub('^%s*(.-)%s*$', '%1')
            local job = pd.job or {}
            local meta = pd.metadata or {}
            return {
                source = src,
                identifier = tostring(pd.citizenid),
                stateId = tostring(pd.citizenid),
                name = fullName ~= '' and fullName or GetPlayerName(src),
                accounts = {
                    cash = tonumber(pd.money and pd.money.cash) or 0,
                    dirty_money = (pd.money and (pd.money.dirty_money or pd.money.blackmoney or pd.money.black_money) ~= nil)
                        and (tonumber(pd.money.dirty_money or pd.money.blackmoney or pd.money.black_money) or 0)
                        or nil,
                    scrap = nil
                },
                faction = job.label and {
                    name = job.name or 'unemployed',
                    label = job.label,
                    grade = tonumber(job.grade and job.grade.level) or 0,
                    gradeLabel = (job.grade and job.grade.name) or ''
                } or nil,
                isDead = meta.isdead == true,
                isDowned = meta.inlaststand == true
            }
        end
        return nil
    end

    if InvBridge.Framework == 'qb' then
        local QBCore = getQBCore()
        local p = QBCore and QBCore.Functions and QBCore.Functions.GetPlayer(src) or nil
        if p and p.PlayerData and p.PlayerData.citizenid then
            local pd = p.PlayerData
            local ci = pd.charinfo or {}
            local fullName = ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):gsub('^%s*(.-)%s*$', '%1')
            local job = pd.job or {}
            local meta = pd.metadata or {}
            return {
                source = src,
                identifier = tostring(pd.citizenid),
                stateId = tostring(pd.citizenid),
                name = fullName ~= '' and fullName or GetPlayerName(src),
                accounts = {
                    cash = tonumber(pd.money and pd.money.cash) or 0,
                    dirty_money = (pd.money and (pd.money.dirty_money or pd.money.blackmoney or pd.money.black_money) ~= nil)
                        and (tonumber(pd.money.dirty_money or pd.money.blackmoney or pd.money.black_money) or 0)
                        or nil,
                    scrap = nil
                },
                faction = job.label and {
                    name = job.name or 'unemployed',
                    label = job.label,
                    grade = tonumber(job.grade and job.grade.level) or 0,
                    gradeLabel = (job.grade and job.grade.name) or ''
                } or nil,
                isDead = meta.isdead == true,
                isDowned = meta.inlaststand == true
            }
        end
        return nil
    end

    if InvBridge.Framework == 'esx' then
        local ESX = getESX()
        local xPlayer = ESX and ESX.GetPlayerFromId and ESX.GetPlayerFromId(src) or nil
        if xPlayer and xPlayer.identifier then
            local job = xPlayer.getJob and xPlayer.getJob() or xPlayer.job or {}
            local cash = 0
            if xPlayer.getMoney then
                cash = tonumber(xPlayer.getMoney()) or 0
            elseif xPlayer.getAccount then
                local acc = xPlayer.getAccount('money')
                cash = tonumber(acc and acc.money) or 0
            end
            local dirty = 0
            if xPlayer.getAccount then
                local bAcc = xPlayer.getAccount('black_money')
                dirty = tonumber(bAcc and bAcc.money) or 0
            end
            local rpName = (xPlayer.getName and xPlayer.getName()) or GetPlayerName(src)
            local plyState = Player(src) and Player(src).state
            local deadFlag = (plyState and (plyState.isDead == true or plyState['arcane:isDead'] == true)) or false
            return {
                source = src,
                identifier = tostring(xPlayer.identifier),
                stateId = makeShortStateId(xPlayer.identifier),
                name = rpName,
                accounts = {
                    cash = cash,
                    dirty_money = dirty,
                    scrap = nil
                },
                faction = job.label and {
                    name = job.name or 'unemployed',
                    label = job.label,
                    grade = tonumber(job.grade) or 0,
                    gradeLabel = job.grade_label or ''
                } or nil,
                isDead = deadFlag,
                isDowned = false
            }
        end
        return nil
    end

    local ident = extractStandaloneIdentifier(src)
    local ped = GetPlayerPed(src)
    local deadPed = (ped and ped > 0 and DoesEntityExist(ped)) and (GetEntityHealth(ped) <= 0) or false
    local roleLbl = (InvConfig.Standalone and InvConfig.Standalone.DefaultRoleLabel) or 'Sopravvissuto'
    return {
        source = src,
        identifier = ident,
        stateId = makeShortStateId(ident),
        name = GetPlayerName(src) or ('Player ' .. tostring(src)),
        accounts = {
            cash = tonumber(InvConfig.Standalone and InvConfig.Standalone.DefaultCash) or 0,
            scrap = 0
        },
        faction = {
            name = 'survivor',
            label = roleLbl,
            grade = 0,
            gradeLabel = ''
        },
        isDead = deadPed,
        isDowned = false
    }
end

local function ensureExternalProfile(src)
    local identInfo = queryLiveIdentity(src)
    if not identInfo or not identInfo.identifier then return nil, nil end

    local cur = ActiveProfiles[src]
    if cur and cur.identifier == identInfo.identifier then
        return cur, identInfo
    end

    if cur and cur.dirty and cur.identifier then
        InvDB.SavePlayerRecord(cur.identifier, cur.inventory, cur.equipment, cur.progression)
    end

    local dbRec = InvDB.LoadPlayerRecord(identInfo.identifier)
    local inv, eq, prog
    local shouldSaveImmediate = false

    if dbRec then
        inv = dbRec.inventory or {}
        eq = dbRec.equipment or {}
        prog = dbRec.progression or defaultProgression()
    else
        inv, eq = buildStarterLoadout()
        prog = defaultProgression()
        shouldSaveImmediate = true
    end

    ActiveProfiles[src] = {
        identifier = identInfo.identifier,
        stateId = identInfo.stateId,
        inventory = inv,
        equipment = eq,
        progression = prog,
        dirty = false
    }

    if shouldSaveImmediate then
        InvDB.SavePlayerRecord(identInfo.identifier, inv, eq, prog)
    end

    return ActiveProfiles[src], identInfo
end

function InvBridge:Notify(src, msg, nType, duration)
    msg = InvLocale.text(msg, src)
    if InvBridge.Framework == 'arcane' then
        return exports['arcane_core']:Notify(src, msg, nType, duration)
    end
    TriggerClientEvent('ox_lib:notify', src, {
        title = InvLocale.text('Inventario', src),
        description = msg,
        type = nType or 'inform',
        duration = duration or 3500,
        position = 'top-right'
    })
end

function InvBridge:GetMoney(src, account)
    local accKey = tostring(account or '')
    if accKey == '' or accKey == 'bank' then return 0 end
    if InvBridge.Framework == 'arcane' then
        return math.max(0, math.floor(tonumber(exports['arcane_core']:GetMoney(src, accKey)) or 0))
    end
    local snap = InvBridge:GetSurvivorSnapshot(src)
    return math.max(0, math.floor(tonumber(snap and snap.accounts and snap.accounts[accKey]) or 0))
end

function InvBridge:AddMoney(src, account, amount, reason)
    local accKey = tostring(account or '')
    local delta = math.floor(tonumber(amount) or 0)
    if accKey == '' or accKey == 'bank' or delta <= 0 then return false end

    if InvBridge.Framework == 'arcane' then
        return exports['arcane_core']:AddMoney(src, accKey, delta, reason) == true
    end

    if InvBridge.Framework == 'esx' then
        local ESX = getESX()
        local xPlayer = ESX and ESX.GetPlayerFromId and ESX.GetPlayerFromId(src) or nil
        if not xPlayer then return false end
        if accKey == 'cash' then
            if xPlayer.addMoney then xPlayer.addMoney(delta, reason) return true end
            if xPlayer.addAccountMoney then xPlayer.addAccountMoney('money', delta, reason) return true end
            return false
        elseif accKey == 'dirty_money' and xPlayer.addAccountMoney then
            xPlayer.addAccountMoney('black_money', delta, reason)
            return true
        end
    elseif InvBridge.Framework == 'qb' or InvBridge.Framework == 'qbox' then
        local p = nil
        if InvBridge.Framework == 'qbox' and GetResourceState('qbx_core') == 'started' then
            local ok, obj = pcall(function() return exports.qbx_core:GetPlayer(src) end)
            if ok then p = obj end
        else
            local QBCore = getQBCore()
            p = QBCore and QBCore.Functions and QBCore.Functions.GetPlayer(src) or nil
        end
        if not p or not p.Functions or not p.Functions.AddMoney then return false end
        local pdMoney = p.PlayerData and p.PlayerData.money or {}
        if accKey == 'cash' then
            return p.Functions.AddMoney('cash', delta, reason or 'arcane_inventory') ~= false
        elseif accKey == 'dirty_money' then
            local qbDirtyKey = (pdMoney.dirty_money ~= nil and 'dirty_money')
                or (pdMoney.blackmoney ~= nil and 'blackmoney')
                or (pdMoney.black_money ~= nil and 'black_money')
                or nil
            if qbDirtyKey then
                return p.Functions.AddMoney(qbDirtyKey, delta, reason or 'arcane_inventory') ~= false
            end
        end
    end

    local prof = ensureExternalProfile(src)
    if not prof then return false end
    prof.progression = type(prof.progression) == 'table' and prof.progression or defaultProgression()
    prof.progression.accounts = type(prof.progression.accounts) == 'table' and prof.progression.accounts or {}
    local cur = math.max(0, math.floor(tonumber(prof.progression.accounts[accKey]) or (accKey == 'cash' and tonumber(InvConfig.Standalone and InvConfig.Standalone.DefaultCash) or 0) or 0))
    prof.progression.accounts[accKey] = cur + delta
    prof.dirty = true
    return true
end

function InvBridge:RemoveMoney(src, account, amount, reason)
    local accKey = tostring(account or '')
    local delta = math.floor(tonumber(amount) or 0)
    if accKey == '' or accKey == 'bank' or delta <= 0 then return false end
    if InvBridge:GetMoney(src, accKey) < delta then return false end

    if InvBridge.Framework == 'arcane' then
        return exports['arcane_core']:RemoveMoney(src, accKey, delta, reason) == true
    end

    if InvBridge.Framework == 'esx' then
        local ESX = getESX()
        local xPlayer = ESX and ESX.GetPlayerFromId and ESX.GetPlayerFromId(src) or nil
        if not xPlayer then return false end
        if accKey == 'cash' then
            if xPlayer.removeMoney then xPlayer.removeMoney(delta, reason) return true end
            if xPlayer.removeAccountMoney then xPlayer.removeAccountMoney('money', delta, reason) return true end
            return false
        elseif accKey == 'dirty_money' and xPlayer.removeAccountMoney then
            xPlayer.removeAccountMoney('black_money', delta, reason)
            return true
        end
    elseif InvBridge.Framework == 'qb' or InvBridge.Framework == 'qbox' then
        local p = nil
        if InvBridge.Framework == 'qbox' and GetResourceState('qbx_core') == 'started' then
            local ok, obj = pcall(function() return exports.qbx_core:GetPlayer(src) end)
            if ok then p = obj end
        else
            local QBCore = getQBCore()
            p = QBCore and QBCore.Functions and QBCore.Functions.GetPlayer(src) or nil
        end
        if not p or not p.Functions or not p.Functions.RemoveMoney then return false end
        local pdMoney = p.PlayerData and p.PlayerData.money or {}
        if accKey == 'cash' then
            return p.Functions.RemoveMoney('cash', delta, reason or 'arcane_inventory') ~= false
        elseif accKey == 'dirty_money' then
            local qbDirtyKey = (pdMoney.dirty_money ~= nil and 'dirty_money')
                or (pdMoney.blackmoney ~= nil and 'blackmoney')
                or (pdMoney.black_money ~= nil and 'black_money')
                or nil
            if qbDirtyKey then
                return p.Functions.RemoveMoney(qbDirtyKey, delta, reason or 'arcane_inventory') ~= false
            end
        end
    end

    local prof = ensureExternalProfile(src)
    if not prof then return false end
    prof.progression = type(prof.progression) == 'table' and prof.progression or defaultProgression()
    prof.progression.accounts = type(prof.progression.accounts) == 'table' and prof.progression.accounts or {}
    local cur = math.max(0, math.floor(tonumber(prof.progression.accounts[accKey]) or (accKey == 'cash' and tonumber(InvConfig.Standalone and InvConfig.Standalone.DefaultCash) or 0) or 0))
    if cur < delta then return false end
    prof.progression.accounts[accKey] = cur - delta
    prof.dirty = true
    return true
end

function InvBridge:GetPlayerInfo(src)
    if InvBridge.Framework == 'arcane' then
        return exports['arcane_core']:GetPlayerInfo(src)
    end
    return queryLiveIdentity(src)
end

function InvBridge:GetSurvivorSnapshot(src)
    if InvBridge.Framework == 'arcane' then
        local snap = exports['arcane_core']:GetSurvivorSnapshot(src)
        if snap then snap.uiFeatures = InvBridge:GetUIFeatures() end
        return snap
    end

    local prof, identInfo = ensureExternalProfile(src)
    if not prof or not identInfo then return nil end

    prof.progression = type(prof.progression) == 'table' and prof.progression or defaultProgression()
    prof.progression.accounts = type(prof.progression.accounts) == 'table' and prof.progression.accounts or {
        cash = tonumber(InvConfig.Standalone and InvConfig.Standalone.DefaultCash) or 0,
        dirty_money = 0,
        scrap = 0
    }
    local pAcc = prof.progression.accounts
    local liveAcc = identInfo.accounts or {}
    local mergedAccounts = {
        cash = (InvBridge.Framework == 'standalone')
            and (tonumber(pAcc.cash) or tonumber(liveAcc.cash) or 0)
            or (tonumber(liveAcc.cash) or 0),
        dirty_money = (liveAcc.dirty_money ~= nil and InvBridge.Framework ~= 'standalone')
            and (tonumber(liveAcc.dirty_money) or 0)
            or (tonumber(pAcc.dirty_money) or 0),
        scrap = tonumber(pAcc.scrap) or 0
    }

    local lvl = math.max(1, tonumber(prof.progression and prof.progression.level) or 1)
    return {
        source = src,
        identifier = identInfo.identifier,
        stateId = identInfo.stateId,
        name = identInfo.name,
        accounts = mergedAccounts,
        faction = identInfo.faction,
        progression = prof.progression,
        xpRequired = xpRequiredForLevel(lvl),
        inventory = prof.inventory,
        equipment = prof.equipment,
        isDead = identInfo.isDead,
        isDowned = identInfo.isDowned,
        uiFeatures = InvBridge:GetUIFeatures()
    }
end

function InvBridge:GetAllLoadedSurvivorsRaw()
    if InvBridge.Framework == 'arcane' then
        return exports['arcane_core']:GetAllLoadedSurvivorsRaw()
    end
    local map = {}
    for _, pid in ipairs(GetPlayers()) do
        local numSrc = tonumber(pid)
        if numSrc then
            local snap = InvBridge:GetSurvivorSnapshot(numSrc)
            if snap then
                map[numSrc] = snap
            end
        end
    end
    return map
end

function InvBridge:SyncInventoryFromExternal(src, newInventory, newEquipment, maxWeight, curWeight)
    if InvBridge.Framework == 'arcane' then
        local snap = exports['arcane_core']:SyncInventoryFromExternal(src, newInventory, newEquipment, maxWeight, curWeight)
        if snap then snap.uiFeatures = InvBridge:GetUIFeatures() end
        return snap
    end

    local prof = ensureExternalProfile(src)
    if not prof then return nil end

    if type(newInventory) == 'table' then prof.inventory = newInventory end
    if type(newEquipment) == 'table' then prof.equipment = newEquipment end
    prof.dirty = true

    local snap = InvBridge:GetSurvivorSnapshot(src)
    if snap then
        snap.maxSlots = InvConfig.BaseMaxSlots or 35
        snap.maxWeight = maxWeight
        snap.weight = curWeight
    end
    return snap
end

function InvBridge:GetCoreObject()
    if InvBridge.Framework == 'arcane' then
        return exports['arcane_core']:GetCoreObject()
    end
    return {
        Skills = isSkillsEnabled() and BuiltinSkillsDef or {}
    }
end

function InvBridge:GetSkillLevel(src, skillId)
    if InvBridge.Framework == 'arcane' then
        return exports['arcane_core']:GetSkillLevel(src, skillId) or 0
    end
    if not isSkillsEnabled() then return 0 end
    local prof = ActiveProfiles[tonumber(src) or 0]
    if not prof or not prof.progression or not prof.progression.skills then return 0 end
    return tonumber(prof.progression.skills[skillId]) or 0
end

function InvBridge:AddXP(src, amount, reason)
    if InvBridge.Framework == 'arcane' then
        pcall(function() exports['arcane_core']:AddXP(src, amount, reason) end)
        return
    end
    if not isSkillsEnabled() then return end
    local prof = ActiveProfiles[tonumber(src) or 0]
    if not prof or not prof.progression then return end

    local gain = math.max(0, math.floor(tonumber(amount) or 0))
    if gain <= 0 then return end
    local prog = prof.progression
    prog.level = math.max(1, tonumber(prog.level) or 1)
    prog.xp = (tonumber(prog.xp) or 0) + gain
    prog.points = tonumber(prog.points) or 0

    local req = xpRequiredForLevel(prog.level)
    while prog.xp >= req do
        prog.xp = prog.xp - req
        prog.level = prog.level + 1
        prog.points = prog.points + 1
        req = xpRequiredForLevel(prog.level)
        InvBridge:Notify(src, ('Salito al Livello %d! (+1 Punto Abilità)'):format(prog.level), 'success', 4000)
    end
    prof.dirty = true
end

function InvBridge:UpgradeSkillForPlayer(src, skillId)
    if InvBridge.Framework == 'arcane' then
        return exports['arcane_core']:UpgradeSkillForPlayer(src, skillId)
    end
    if not isSkillsEnabled() then return false end
    local def = BuiltinSkillsDef[tostring(skillId or '')]
    local prof = ActiveProfiles[tonumber(src) or 0]
    if not def or not prof or not prof.progression then return false end

    local prog = prof.progression
    local pts = tonumber(prog.points) or 0
    prog.skills = type(prog.skills) == 'table' and prog.skills or {}
    local cur = tonumber(prog.skills[def.id]) or 0
    if pts <= 0 or cur >= (def.maxLevel or 10) then return false end

    prog.points = pts - 1
    prog.skills[def.id] = cur + 1
    prof.dirty = true
    return true
end

function InvBridge:AddVital(src, vitalName, delta)
    if InvBridge.Framework == 'arcane' then
        return exports['arcane_core']:AddVital(src, vitalName, delta)
    end
    local d = tonumber(delta) or 0
    if d == 0 then return end

    if (InvBridge.Framework == 'qbox' or InvBridge.Framework == 'qb') and (vitalName == 'hunger' or vitalName == 'thirst') then
        local p = nil
        if InvBridge.Framework == 'qbox' and GetResourceState('qbx_core') == 'started' then
            pcall(function() p = exports.qbx_core:GetPlayer(src) end)
        else
            local QBCore = getQBCore()
            if QBCore and QBCore.Functions then p = QBCore.Functions.GetPlayer(src) end
        end
        if p and p.PlayerData and p.Functions and p.Functions.SetMetaData then
            local curVal = tonumber(p.PlayerData.metadata and p.PlayerData.metadata[vitalName]) or 50
            local newVal = math.max(0, math.min(100, curVal + d))
            p.Functions.SetMetaData(vitalName, newVal)
            local h = vitalName == 'hunger' and newVal or (tonumber(p.PlayerData.metadata and p.PlayerData.metadata.hunger) or 100)
            local t = vitalName == 'thirst' and newVal or (tonumber(p.PlayerData.metadata and p.PlayerData.metadata.thirst) or 100)
            TriggerClientEvent('hud:client:UpdateNeeds', src, h, t)
        end
        return
    end

    if InvBridge.Framework == 'esx' and (vitalName == 'hunger' or vitalName == 'thirst') then
        local statusVal = math.floor(math.abs(d) * 10000)
        if d > 0 then
            TriggerClientEvent('esx_status:add', src, vitalName, statusVal)
        else
            TriggerClientEvent('esx_status:remove', src, vitalName, statusVal)
        end
    end
end

function InvBridge:RevivePlayer(targetSrc, medicSrc)
    if InvBridge.Framework == 'arcane' then
        return exports['arcane_core']:RevivePlayer(targetSrc, medicSrc)
    end
    if InvBridge.Framework == 'qb' or InvBridge.Framework == 'qbox' then
        TriggerClientEvent('hospital:client:Revive', targetSrc)
    elseif InvBridge.Framework == 'esx' then
        TriggerClientEvent('esx_ambulancejob:revive', targetSrc)
    else
        TriggerClientEvent('arcane_inventory:client:standaloneRevive', targetSrc)
    end
end

function InvBridge:IsVehiclePlateOwned(cleanPlate)
    if InvBridge.Framework == 'arcane' then
        local ok, res = pcall(function() return exports['arcane_core']:IsVehiclePlateOwned(cleanPlate) end)
        return ok and res == true
    end
    if InvBridge.Framework == 'qb' or InvBridge.Framework == 'qbox' then
        local ok, row = pcall(function()
            return MySQL.scalar.await('SELECT 1 FROM `player_vehicles` WHERE REPLACE(UPPER(`plate`), " ", "") = ? LIMIT 1', { cleanPlate })
        end)
        return ok and row ~= nil
    end
    if InvBridge.Framework == 'esx' then
        local ok, row = pcall(function()
            return MySQL.scalar.await('SELECT 1 FROM `owned_vehicles` WHERE REPLACE(UPPER(`plate`), " ", "") = ? LIMIT 1', { cleanPlate })
        end)
        return ok and row ~= nil
    end
    return false
end

function InvBridge:FlushPlayerSave(src, dropFromCache)
    src = tonumber(src)
    if not src or InvBridge.Framework == 'arcane' then return end
    local prof = ActiveProfiles[src]
    if prof and prof.identifier and prof.dirty then
        InvDB.SavePlayerRecord(prof.identifier, prof.inventory, prof.equipment, prof.progression)
        prof.dirty = false
    end
    if dropFromCache then
        ActiveProfiles[src] = nil
    end
end

function InvBridge:SaveAllActivePlayers()
    if InvBridge.Framework == 'arcane' then return end
    for src, prof in pairs(ActiveProfiles) do
        if prof and prof.identifier and prof.dirty then
            InvDB.SavePlayerRecord(prof.identifier, prof.inventory, prof.equipment, prof.progression)
            prof.dirty = false
        end
    end
end

if InvBridge.Framework ~= 'arcane' then
    CreateThread(function()
        while true do
            Wait(120000)
            InvBridge:SaveAllActivePlayers()
        end
    end)
end

local function triggerExternalLoadForSource(src)
    src = tonumber(src)
    if not src or src <= 0 or InvBridge.Framework == 'arcane' then return end
    local snap = InvBridge:GetSurvivorSnapshot(src)
    if snap and InvBridge.OnPlayerLoadedCallback then
        InvBridge.OnPlayerLoadedCallback(src, snap)
    end
end

RegisterNetEvent('arcane_inventory:server:playerJoined', function()
    local src = source
    if InvBridge.Framework == 'arcane' then return end
    CreateThread(function()
        for _ = 1, 5 do
            if queryLiveIdentity(src) then
                triggerExternalLoadForSource(src)
                return
            end
            Wait(600)
        end
    end)
end)

RegisterNetEvent('QBCore:Server:OnPlayerLoaded', function()
    local src = source
    CreateThread(function()
        Wait(250)
        triggerExternalLoadForSource(src)
    end)
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(qbPlayer)
    local src = qbPlayer and qbPlayer.PlayerData and qbPlayer.PlayerData.source
    if src then
        CreateThread(function()
            Wait(250)
            triggerExternalLoadForSource(src)
        end)
    end
end)

RegisterNetEvent('QBCore:Server:OnPlayerUnload', function(srcArg)
    local src = tonumber(srcArg) or source
    InvBridge:FlushPlayerSave(src, true)
    if InvBridge.OnPlayerUnloadedCallback then
        InvBridge.OnPlayerUnloadedCallback(src)
    end
end)

AddEventHandler('esx:playerLoaded', function(playerId)
    local src = tonumber(playerId) or source
    CreateThread(function()
        Wait(250)
        triggerExternalLoadForSource(src)
    end)
end)

AddEventHandler('esx:playerDropped', function(playerId)
    local src = tonumber(playerId) or source
    InvBridge:FlushPlayerSave(src, true)
    if InvBridge.OnPlayerUnloadedCallback then
        InvBridge.OnPlayerUnloadedCallback(src)
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    InvBridge:FlushPlayerSave(src, true)
    if InvBridge.OnPlayerUnloadedCallback then
        InvBridge.OnPlayerUnloadedCallback(src)
    end
end)

local LastRespawnDropAt = {}

local function hasExternalAmbulanceResource()
    local known = { 'arcane_medical', 'esx_ambulancejob', 'qb-ambulancejob', 'qbx_medical', 'wasabi_ambulance', 'ars_ambulancejob' }
    for _, res in ipairs(known) do
        if GetResourceState(res) == 'started' then
            return true
        end
    end
    return false
end

RegisterNetEvent('arcane_inventory:server:onStandaloneRespawnDrop', function(deathPos)
    local src = source
    if InvBridge.Framework == 'arcane' then return end

    local ds = InvConfig and InvConfig.DeathAndSearch
    if not ds or ds.AutoDropOnRespawn == false then return end
    if ds.AutoDropOnRespawn == 'auto' and (InvBridge.Framework ~= 'standalone' or hasExternalAmbulanceResource()) then
        return
    end

    local now = os.time()
    if LastRespawnDropAt[src] and (now - LastRespawnDropAt[src]) < 10 then return end
    LastRespawnDropAt[src] = now

    local coords = nil
    if type(deathPos) == 'table' and tonumber(deathPos.x) and tonumber(deathPos.y) and tonumber(deathPos.z) then
        coords = vec3(tonumber(deathPos.x), tonumber(deathPos.y), tonumber(deathPos.z))
    end

    if DropPlayerLootOnDeath then
        DropPlayerLootOnDeath(src, coords, false)
    end
end)
