local Core = InvBridge

lib.addCommand('giveitem', {
    help = InvLocale.text('Consegna un oggetto nell\'inventario di un giocatore'),
    params = {
        { name = 'target', type = 'playerId', help = InvLocale.text('ID giocatore') },
        { name = 'item', type = 'string', help = InvLocale.text('Nome oggetto (es. water, medkit, WEAPON_PISTOL)') },
        { name = 'count', type = 'number', help = InvLocale.text('Quantità'), optional = true }
    },
    restricted = 'group.admin'
}, function(source, args)
    local info = Core:GetPlayerInfo(args.target)
    if not info then return end
    local qty = args.count or 1
    local ok, err = AddItem(args.target, args.item, qty)
    if ok then
        Core:Notify(args.target, ('Hai ricevuto %dx %s'):format(qty, args.item), 'success')
        if source > 0 and source ~= args.target then
            TriggerClientEvent('ox_lib:notify', source, { description = InvLocale.text(('Dato %dx %s a %s'):format(qty, args.item, info.name), source), type = 'success' })
        end
    elseif source > 0 then
        TriggerClientEvent('ox_lib:notify', source, { description = InvLocale.text(('Errore giveitem: %s'):format(tostring(err)), source), type = 'error' })
    end
end)

lib.addCommand('clearinv', {
    help = InvLocale.text('Svuota l\'inventario di un giocatore'),
    params = {
        { name = 'target', type = 'playerId', help = InvLocale.text('ID giocatore'), optional = true }
    },
    restricted = 'group.admin'
}, function(source, args)
    local targetId = args.target or source
    ClearInventory(targetId, false, true)
    Core:Notify(targetId, 'Inventario svuotato da un amministratore.', 'inform')
end)

lib.addCommand('openstash', {
    help = InvLocale.text('Crea o apre qualsiasi Stash Persistente su database (per test o amministrazione)'),
    params = {
        { name = 'id', type = 'string', help = InvLocale.text('ID univoco dello stash (es. cassa_test, armadio_vip)') },
        { name = 'slots', type = 'number', help = InvLocale.text('Numero slot (default 30)'), optional = true },
        { name = 'kg', type = 'number', help = InvLocale.text('Peso massimo in kg (default 60)'), optional = true }
    },
    restricted = 'group.admin'
}, function(source, args)
    if source <= 0 or not args.id then return end
    local stashId = args.id:sub(1, 6) == 'stash_' and args.id or ('stash_' .. args.id)
    local slots = math.max(4, math.min(80, tonumber(args.slots) or 30))
    local maxW = math.max(5, tonumber(args.kg) or 60) * 1000
    exports[GetCurrentResourceName()]:OpenCustomStash(source, stashId, ('Contenitore [%s]'):format(args.id), slots, maxW)
end)
