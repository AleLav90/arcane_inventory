local Core = InvServer.Core

function InvServer.BuildWeaponAttachmentSlotsInfo(item)
    if not item or not item.weapon or not GetWeaponSupportedAttachments then return nil end
    local sup = GetWeaponSupportedAttachments(item.name)
    local installed = (item.metadata and type(item.metadata.attachments) == 'table') and item.metadata.attachments or {}
    local slotsInfo = {}
    for _, slotCfg in ipairs(WeaponCustomConfig and WeaponCustomConfig.AttachmentSlots or {}) do
        local compHashName = sup and sup[slotCfg.id] or nil
        local attDef = GetItemDefinition(slotCfg.item)
        local instCode = compHashName and installed[slotCfg.id] or nil
        local instDef = instCode and GetItemDefinition(instCode) or nil
        slotsInfo[#slotsInfo + 1] = {
            slotId = slotCfg.id,
            label = slotCfg.label,
            icon = slotCfg.icon,
            supported = compHashName ~= nil,
            component = compHashName,
            expectedItem = slotCfg.item,
            expectedLabel = (attDef and attDef.label) or slotCfg.label,
            installedItem = instCode,
            installedLabel = instDef and instDef.label or nil
        }
    end
    return slotsInfo
end

lib.callback.register('arcane_inventory:setWeaponAttachment', function(src, data)
    local pState = InvServer.EnsurePlayerLoaded(src)
    if not pState or type(data) ~= 'table' then return { ok = false } end

    local weaponContainerId = data.weaponContainer or 'player'
    local okWAccess, wErr = ValidateContainerAccess(src, weaponContainerId, 'write')
    if not okWAccess then
        if wErr then Core:Notify(src, wErr, 'error') end
        return { ok = false }
    end

    local wInv = InvServer.GetContainerRef(src, weaponContainerId, { allowCreateDrop = false })
    if not wInv or wInv.type == 'equipment' or wInv.type == 'psearch' then
        return { ok = false }
    end

    local wKey = tostring(math.floor(tonumber(data.weaponSlot) or 0))
    local wItem = wInv.items[wKey]
    if not wItem or not wItem.weapon then return { ok = false } end

    local sup = GetWeaponSupportedAttachments and GetWeaponSupportedAttachments(wItem.name) or nil
    local attachSlot = tostring(data.attachSlot or '')
    local compHashName = sup and sup[attachSlot] or nil
    if not compHashName then
        Core:Notify(src, 'Questo accessorio non è supportato su quest\'arma!', 'error')
        return { ok = false }
    end

    local expectedItemCode = nil
    for _, sc in ipairs(WeaponCustomConfig.AttachmentSlots or {}) do
        if sc.id == attachSlot then
            expectedItemCode = sc.item
            break
        end
    end
    if not expectedItemCode then return { ok = false } end
    local expectedDef = GetItemDefinition(expectedItemCode)

    wItem.metadata = type(wItem.metadata) == 'table' and wItem.metadata or { durability = 100 }
    wItem.metadata.attachments = type(wItem.metadata.attachments) == 'table' and wItem.metadata.attachments or {}

    if data.action == 'install' then
        if wItem.metadata.attachments[attachSlot] == expectedItemCode then
            return { ok = false }
        end

        local consumed = false
        if data.sourceContainer and data.sourceSlot then
            local okSAccess = ValidateContainerAccess(src, data.sourceContainer, 'write')
            if okSAccess then
                local sInv = InvServer.GetContainerRef(src, data.sourceContainer, { allowCreateDrop = false })
                if sInv and sInv.type ~= 'psearch' then
                    local sKey = tostring(math.floor(tonumber(data.sourceSlot) or 0))
                    local sIt = sInv.items[sKey]
                    if sIt and sIt.name == expectedItemCode and (sIt.count or 0) > 0 then
                        if sIt.count <= 1 then sInv.items[sKey] = nil else sIt.count = sIt.count - 1 end
                        if sInv.type == 'stash' then InvDB.SaveStash(sInv) end
                        if sInv.type == 'drop' then InvServer.CleanupDropIfEmpty(sInv.id) end
                        consumed = true
                    end
                end
            end
        end

        if not consumed then
            if RemoveItem(src, expectedItemCode, 1) then
                consumed = true
            else
                local wornBag = InvServer.GetWornBagStash(src)
                if wornBag and type(wornBag.items) == 'table' then
                    for k, bIt in pairs(wornBag.items) do
                        if type(bIt) == 'table' and bIt.name == expectedItemCode and (bIt.count or 0) > 0 then
                            if bIt.count <= 1 then wornBag.items[k] = nil else bIt.count = bIt.count - 1 end
                            InvDB.SaveStash(wornBag)
                            consumed = true
                            break
                        end
                    end
                end
            end
        end

        if not consumed then
            Core:Notify(src, ('Non possiedi "%s" nello zaino!'):format(expectedDef and expectedDef.label or expectedItemCode), 'error')
            return { ok = false }
        end

        local prevInstalled = wItem.metadata.attachments[attachSlot]
        if prevInstalled and GetItemDefinition(prevInstalled) then
            if not AddItem(src, prevInstalled, 1, { durability = 100 }, nil, { skipSync = true }) then
                InvServer.AddOrMergeToNearbyGroundDrop(src, GetItemDefinition(prevInstalled), 1, { durability = 100 })
            end
        end

        wItem.metadata.attachments[attachSlot] = expectedItemCode
        Core:Notify(src, ('Montato %s su %s!'):format(expectedDef and expectedDef.label or 'Accessorio', wItem.label), 'success', 2200)
    elseif data.action == 'remove' then
        local curInstalled = wItem.metadata.attachments[attachSlot]
        if not curInstalled then return { ok = false } end
        local instDef = GetItemDefinition(curInstalled)
        if instDef and not AddItem(src, curInstalled, 1, { durability = 100 }, nil, { skipSync = true }) then
            Core:Notify(src, 'Zaino pieno! Libera spazio o peso per smontare questo accessorio.', 'error')
            return { ok = false }
        end
        wItem.metadata.attachments[attachSlot] = nil
        Core:Notify(src, ('Smontato %s da %s.'):format(instDef and instDef.label or 'Accessorio', wItem.label), 'inform', 2200)
    else
        return { ok = false }
    end

    wItem.attachmentSlots = InvServer.BuildWeaponAttachmentSlotsInfo(wItem)
    if wInv.type == 'stash' then
        InvDB.SaveStash(wInv)
        TriggerEvent('arcane:server:stashModified', src, wInv.id)
    elseif wInv.type == 'drop' then
        TriggerClientEvent('arcane_inventory:client:syncDrops', -1, GetPublicDrops())
    end

    InvServer.SyncToCoreAndClient(src)
    if wInv.type == 'player' then
        TriggerClientEvent('arcane_inventory:client:syncWeaponAttachments', src, wItem.name, tonumber(wKey), wItem.metadata.attachments)
    end

    local activeIntId = (type(data.activeInternalId) == 'string' and data.activeInternalId ~= '') and data.activeInternalId or nil
    local intMap = InvServer.BuildInternalStashesMap(src, data.activeInternalIds, activeIntId)
    return {
        ok = true,
        weaponItem = wItem,
        player = InvServer.GetFullClientPayload(src),
        secondary = InvServer.BuildSecondaryPayload(src, data.activeSecondaryId),
        internalStash = activeIntId and intMap[activeIntId] or nil,
        internalStashes = intMap
    }
end)
