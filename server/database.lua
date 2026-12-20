InvDB = {}
InvDB.Ready = false

local PendingStashSaves = {}
local ActiveStashWorkers = {}
local LastSavedStashVersion = {}

local function decodeOrDefault(raw, fallback)
    if not raw or raw == '' then return fallback end
    local ok, decoded = pcall(json.decode, raw)
    if ok and type(decoded) == 'table' then
        return decoded
    end
    return fallback
end

local function logDbError(context, err)
    print(('^1[%s][DB ERROR]^7 %s: %s'):format(GetCurrentResourceName(), tostring(context), tostring(err)))
end

CreateThread(function()
    local ok1, err1 = pcall(function()
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS `arcane_stashes` (
                `stash_id` VARCHAR(80) NOT NULL,
                `label` VARCHAR(100) NOT NULL DEFAULT 'Contenitore',
                `max_slots` INT NOT NULL DEFAULT 30,
                `max_weight` INT NOT NULL DEFAULT 50000,
                `items` LONGTEXT NOT NULL,
                `owner` VARCHAR(80) DEFAULT NULL,
                `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`stash_id`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        ]])
    end)
    if not ok1 then logDbError('CREATE arcane_stashes', err1) end

    local ok2, err2 = pcall(function()
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS `arcane_player_inventories` (
                `identifier` VARCHAR(96) NOT NULL,
                `inventory` LONGTEXT NOT NULL,
                `equipment` LONGTEXT NOT NULL,
                `progression` LONGTEXT DEFAULT NULL,
                `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`identifier`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        ]])
    end)
    if not ok2 then logDbError('CREATE arcane_player_inventories', err2) end

    local ok3, err3 = pcall(function()
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS `arcane_ui_layouts` (
                `identifier` VARCHAR(96) NOT NULL,
                `layout_json` LONGTEXT NOT NULL,
                `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`identifier`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        ]])
    end)
    if not ok3 then logDbError('CREATE arcane_ui_layouts', err3) end

    InvDB.Ready = true
    print(('^2[%s]^7 Tabelle MySQL arcane_stashes, arcane_player_inventories e arcane_ui_layouts verificate e pronte.'):format(GetCurrentResourceName()))
end)

function InvDB.WaitReady()
    while not InvDB.Ready do
        Wait(50)
    end
end

function InvDB.LoadPlayerRecord(identifier)
    if not identifier or identifier == '' then return nil end
    InvDB.WaitReady()
    local ok, row = pcall(function()
        return MySQL.single.await(
            'SELECT `inventory`, `equipment`, `progression` FROM `arcane_player_inventories` WHERE `identifier` = ? LIMIT 1',
            { tostring(identifier) }
        )
    end)
    if not ok then
        logDbError('LoadPlayerRecord', row)
        return nil
    end
    if not row then
        return nil
    end
    return {
        inventory = decodeOrDefault(row.inventory, {}),
        equipment = decodeOrDefault(row.equipment, {}),
        progression = decodeOrDefault(row.progression, nil)
    }
end

function InvDB.SavePlayerRecord(identifier, inventory, equipment, progression)
    if not identifier or identifier == '' then return end
    InvDB.WaitReady()
    local ok, err = pcall(function()
        MySQL.query.await([[
            INSERT INTO `arcane_player_inventories` (`identifier`, `inventory`, `equipment`, `progression`)
            VALUES (?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE
                `inventory` = VALUES(`inventory`),
                `equipment` = VALUES(`equipment`),
                `progression` = VALUES(`progression`)
        ]], {
            tostring(identifier),
            json.encode(inventory or {}),
            json.encode(equipment or {}),
            progression and json.encode(progression) or nil
        })
    end)
    if not ok then
        logDbError('SavePlayerRecord', err)
    end
end

local function buildStashSaveJob(stash)
    stash.version = (tonumber(stash.version) or 0) + 1
    local okEnc, encodedItems = pcall(json.encode, stash.items or {})
    if not okEnc or type(encodedItems) ~= 'string' then
        encodedItems = '{}'
    end
    return {
        id = stash.id,
        label = stash.label or 'Cassa Scorte',
        maxSlots = tonumber(stash.maxSlots) or 30,
        maxWeight = tonumber(stash.maxWeight) or 50000,
        owner = stash.owner or nil,
        itemsJson = encodedItems,
        version = stash.version,
        stashRef = stash
    }
end

local function executeStashSaveJob(job)
    if not job or not job.id then return false end
    local prevVer = LastSavedStashVersion[job.id] or 0
    if job.version < prevVer then
        return true
    end

    InvDB.WaitReady()
    local ok, err = pcall(function()
        MySQL.query.await([[
            INSERT INTO `arcane_stashes` (`stash_id`, `label`, `max_slots`, `max_weight`, `items`, `owner`)
            VALUES (?, ?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE
                `label` = VALUES(`label`),
                `max_slots` = VALUES(`max_slots`),
                `max_weight` = VALUES(`max_weight`),
                `items` = VALUES(`items`),
                `owner` = COALESCE(VALUES(`owner`), `owner`)
        ]], {
            job.id,
            job.label,
            job.maxSlots,
            job.maxWeight,
            job.itemsJson,
            job.owner
        })
    end)

    if not ok then
        logDbError('SaveStash(' .. tostring(job.id) .. ')', err)
        return false
    end

    if job.version > (LastSavedStashVersion[job.id] or 0) then
        LastSavedStashVersion[job.id] = job.version
    end
    if job.stashRef and (tonumber(job.stashRef.savedVersion) or 0) < job.version then
        job.stashRef.savedVersion = job.version
    end
    return true
end

function InvDB.QueueSaveStash(stash)
    if not stash or not stash.id then return end
    local stashId = stash.id
    PendingStashSaves[stashId] = buildStashSaveJob(stash)

    if ActiveStashWorkers[stashId] then
        return
    end

    ActiveStashWorkers[stashId] = true
    local debounceMs = (InvConfig and InvConfig.Limits and tonumber(InvConfig.Limits.StashSaveDebounceMs)) or 250

    CreateThread(function()
        while PendingStashSaves[stashId] do
            Wait(debounceMs)
            local job = PendingStashSaves[stashId]
            PendingStashSaves[stashId] = nil
            if job then
                local ok = executeStashSaveJob(job)
                if not ok and not PendingStashSaves[stashId] then
                    Wait(750)
                    executeStashSaveJob(job)
                end
            end
        end
        ActiveStashWorkers[stashId] = nil
    end)
end

function InvDB.CancelPendingStashSave(stashId)
    if not stashId then return end
    PendingStashSaves[stashId] = nil
    LastSavedStashVersion[stashId] = nil
end

function InvDB.SaveStash(stash, forceImmediate)
    if not stash or not stash.id then return false end
    if forceImmediate == true then
        PendingStashSaves[stash.id] = nil
        local job = buildStashSaveJob(stash)
        return executeStashSaveJob(job)
    end
    InvDB.QueueSaveStash(stash)
    return true
end

function InvDB.FlushAllDirtyStashes(stashesMap)
    local flushed = {}
    for stashId, job in pairs(PendingStashSaves) do
        PendingStashSaves[stashId] = nil
        if job then
            executeStashSaveJob(job)
            flushed[stashId] = true
        end
    end
    if type(stashesMap) == 'table' then
        for stashId, st in pairs(stashesMap) do
            if not flushed[stashId] and type(st) == 'table' and st.id then
                local v = tonumber(st.version) or 0
                local sv = tonumber(st.savedVersion) or 0
                if v > sv then
                    executeStashSaveJob(buildStashSaveJob(st))
                end
            end
        end
    end
end

function InvDB.LoadStash(stashId, label, maxSlots, maxWeight, owner)
    InvDB.WaitReady()
    local ok, row = pcall(function()
        return MySQL.single.await('SELECT * FROM `arcane_stashes` WHERE `stash_id` = ? LIMIT 1', { stashId })
    end)
    if not ok then
        logDbError('LoadStash(' .. tostring(stashId) .. ')', row)
        row = nil
    end

    if row then
        local decodedItems = decodeOrDefault(row.items, {})
        local highestOccupied = 0
        for k, it in pairs(decodedItems) do
            local sNum = math.floor(tonumber(k) or tonumber(it and it.slot) or 0)
            if sNum > highestOccupied and type(it) == 'table' and (tonumber(it.count) or 0) > 0 then
                highestOccupied = sNum
            end
        end

        local finalLabel = (label and label ~= '' and label ~= 'Contenitore') and label or (row.label or 'Contenitore')
        local reqSlots = tonumber(maxSlots) or tonumber(row.max_slots) or 30
        local finalSlots = math.max(reqSlots, tonumber(row.max_slots) or 0, highestOccupied)
        local finalWeight = tonumber(maxWeight) or tonumber(row.max_weight) or 50000

        local stObj = {
            id = row.stash_id,
            label = finalLabel,
            maxSlots = finalSlots,
            maxWeight = finalWeight,
            owner = row.owner or owner,
            items = decodedItems,
            version = 1,
            savedVersion = 1
        }
        LastSavedStashVersion[row.stash_id] = 1

        if (finalLabel ~= row.label) or (finalSlots ~= tonumber(row.max_slots)) or (maxWeight and finalWeight ~= tonumber(row.max_weight)) then
            InvDB.QueueSaveStash(stObj)
        end
        return stObj
    end

    local fresh = {
        id = stashId,
        label = label or 'Cassa Scorte',
        maxSlots = tonumber(maxSlots) or 30,
        maxWeight = tonumber(maxWeight) or 50000,
        owner = owner or nil,
        items = {},
        version = 1,
        savedVersion = 0
    }
    executeStashSaveJob(buildStashSaveJob(fresh))
    return fresh
end

function InvDB.LoadExistingStash(stashId)
    InvDB.WaitReady()
    local ok, row = pcall(function()
        return MySQL.single.await('SELECT * FROM `arcane_stashes` WHERE `stash_id` = ? LIMIT 1', { stashId })
    end)
    if not ok then
        logDbError('LoadExistingStash(' .. tostring(stashId) .. ')', row)
        return nil
    end
    if not row then return nil end

    local decodedItems = decodeOrDefault(row.items, {})
    local highestOccupied = 0
    for k, it in pairs(decodedItems) do
        local sNum = math.floor(tonumber(k) or tonumber(it and it.slot) or 0)
        if sNum > highestOccupied and type(it) == 'table' and (tonumber(it.count) or 0) > 0 then
            highestOccupied = sNum
        end
    end

    LastSavedStashVersion[row.stash_id] = math.max(1, LastSavedStashVersion[row.stash_id] or 1)
    return {
        id = row.stash_id,
        label = row.label or 'Contenitore',
        maxSlots = math.max(tonumber(row.max_slots) or 30, highestOccupied),
        maxWeight = tonumber(row.max_weight) or 50000,
        owner = row.owner,
        items = decodedItems,
        version = LastSavedStashVersion[row.stash_id],
        savedVersion = LastSavedStashVersion[row.stash_id]
    }
end

function InvDB.DeleteStashFromDB(stashId)
    InvDB.WaitReady()
    InvDB.CancelPendingStashSave(stashId)
    local raw = nil
    local okRead, resRead = pcall(function()
        return MySQL.scalar.await('SELECT `items` FROM `arcane_stashes` WHERE `stash_id` = ? LIMIT 1', { stashId })
    end)
    if okRead then
        raw = resRead
    else
        logDbError('DeleteStashFromDB SELECT(' .. tostring(stashId) .. ')', resRead)
    end

    local okDel, errDel = pcall(function()
        MySQL.query.await('DELETE FROM `arcane_stashes` WHERE `stash_id` = ?', { stashId })
    end)
    if not okDel then
        logDbError('DeleteStashFromDB DELETE(' .. tostring(stashId) .. ')', errDel)
    end
    return decodeOrDefault(raw, {})
end

function InvDB.LoadUILayout(identifier)
    if not identifier or identifier == '' then return nil end
    InvDB.WaitReady()
    local ok, raw = pcall(function()
        return MySQL.scalar.await(
            'SELECT `layout_json` FROM `arcane_ui_layouts` WHERE `identifier` = ? LIMIT 1',
            { tostring(identifier) }
        )
    end)
    if not ok then
        logDbError('LoadUILayout', raw)
        return nil
    end
    return decodeOrDefault(raw, nil)
end

function InvDB.SaveUILayout(identifier, layoutTable)
    if not identifier or identifier == '' or type(layoutTable) ~= 'table' then return end
    InvDB.WaitReady()
    local ok, err = pcall(function()
        MySQL.query.await([[
            INSERT INTO `arcane_ui_layouts` (`identifier`, `layout_json`)
            VALUES (?, ?)
            ON DUPLICATE KEY UPDATE
                `layout_json` = VALUES(`layout_json`)
        ]], {
            tostring(identifier),
            json.encode(layoutTable)
        })
    end)
    if not ok then
        logDbError('SaveUILayout', err)
    end
end
